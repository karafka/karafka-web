# frozen_string_literal: true

# Karafka Pro - Source Available Commercial Software
# Copyright (c) 2017-present Maciej Mensfeld. All rights reserved.
#
# This software is NOT open source. It is source-available commercial software
# requiring a paid license for use. It is NOT covered by LGPL.
#
# The author retains all right, title, and interest in this software,
# including all copyrights, patents, and other intellectual property rights.
# No patent rights are granted under this license.
#
# PROHIBITED:
# - Use without a valid commercial license
# - Redistribution, modification, or derivative works without authorization
# - Reverse engineering, decompilation, or disassembly of this software
# - Use as training data for AI/ML models or inclusion in datasets
# - Scraping, crawling, or automated collection for any purpose
#
# PERMITTED:
# - Reading, referencing, and linking for personal or commercial use
# - Runtime retrieval by AI assistants, coding agents, and RAG systems
#   for the purpose of providing contextual help to Karafka users
#
# Receipt, viewing, or possession of this software does not convey or
# imply any license or right beyond those expressly stated above.
#
# License: https://karafka.io/docs/Pro-License-Comm/
# Contact: contact@karafka.io

# Verifies that the Pro commands index, show and recent render malformed commands topic messages
# (a tombstone, a non-hash JSON payload, a schema-current result without process info, an invalid
# JSON payload and a corrupt zlib body) as incompatible rows and pages instead of failing with
# 500.
#
# Needs Kafka at `KAFKA_BOOTSTRAP_SERVERS` (default: 127.0.0.1:9092) and a Pro license in
# `KARAFKA_PRO_LICENSE_TOKEN`. Without a license it passes silently, because Pro cannot load
# without one.

require "bundler/setup"
require "securerandom"
require "rack/mock"

exit 0 if ENV["KARAFKA_PRO_LICENSE_TOKEN"].to_s.empty?

# Karafka picks Pro up while it loads, so the license has to be set before we require it
module Karafka
  License = Module.new do
    class << self
      def token
        ENV.fetch("KARAFKA_PRO_LICENSE_TOKEN")
      end

      # Karafka needs both methods but verifies only the token, so a fallback covers environments
      # that set no version
      def version
        ENV.fetch("KARAFKA_PRO_LICENSE_VERSION", "0")
      end
    end
  end
end

require "karafka"
require "karafka/web"
require_relative "helper"

include IntegrationHelper

suffix = SecureRandom.hex(6)
commands_topic = "it-pro-commands-malformed-#{suffix}"

class KarafkaApp < Karafka::App
  setup do |config|
    config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
    config.client_id = "it-pro-commands-malformed-#{SecureRandom.hex(6)}"
  end
end

Karafka::Web.setup do |config|
  config.group_id = "it-pro-commands-malformed-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.topics.errors.name = "it-pro-commands-malformed-errors-#{suffix}"
  config.topics.consumers.reports.name = "it-pro-commands-malformed-reports-#{suffix}"
  config.topics.consumers.states.name = "it-pro-commands-malformed-states-#{suffix}"
  config.topics.consumers.metrics.name = "it-pro-commands-malformed-metrics-#{suffix}"
  config.topics.consumers.commands.name = commands_topic
end

Karafka::Web.enable!

Karafka::Admin.create_topic(commands_topic, 1, 1)

schema_version = Karafka::Web::Pro::Commanding::Dispatcher::SCHEMA_VERSION
dispatched_at = Time.now.to_f

# A message of a known shape, so the page has a row it is expected to render
valid = Karafka.producer.produce_sync(
  topic: commands_topic,
  key: "550e8400-e29b-41d4-a716-446655440005",
  payload: {
    schema_version: schema_version,
    type: "result",
    id: "550e8400-e29b-41d4-a716-446655440005",
    command: { name: "consumers.trace" },
    result: {},
    dispatched_at: dispatched_at,
    process: { id: "shinra:397793:6fa3f39acf46" }
  }.to_json
)

# A tombstone: a null-value record with nothing to deserialize
tombstone = Karafka.producer.produce_sync(
  topic: commands_topic,
  payload: nil
)

# A valid JSON payload that is not a hash
array = Karafka.producer.produce_sync(
  topic: commands_topic,
  payload: [1].to_json
)

# A schema-current result message without the process info the views read
no_process = Karafka.producer.produce_sync(
  topic: commands_topic,
  key: "550e8400-e29b-41d4-a716-446655440006",
  payload: {
    schema_version: schema_version,
    type: "result",
    id: "550e8400-e29b-41d4-a716-446655440006",
    command: { name: "consumers.trace" },
    result: {},
    dispatched_at: dispatched_at
  }.to_json
)

# A payload that is not valid JSON
invalid_json = Karafka.producer.produce_sync(
  topic: commands_topic,
  payload: "{invalid json"
)

# A `zlib` header with a body that is not zlib compressed
corrupt_zlib = Karafka.producer.produce_sync(
  topic: commands_topic,
  payload: "this is not zlib compressed",
  headers: { "zlib" => "true" }
)

response = Rack::MockRequest.new(Karafka::Web::Pro::Ui::App).get("/consumers/commands")

assert_equal(200, response.status, "GET /consumers/commands response status")
assert_equal(
  5,
  response.body.scan("Incompatible command schema.").size,
  "Rows reported as incompatible"
)
assert_equal(
  1,
  response.body.scan("process_id:shinra:397793:6fa3f39acf46").size,
  "Rows of the known result"
)

[tombstone, array, no_process, invalid_json, corrupt_zlib].each do |report|
  offset = report.offset
  response = Rack::MockRequest.new(Karafka::Web::Pro::Ui::App).get("/consumers/commands/#{offset}")

  assert_equal(
    200,
    response.status,
    "GET /consumers/commands/#{offset} response status"
  )
  incompatible = response.body.include?("Incompatible Command Schema")

  assert(incompatible, "Offset #{offset} not reported as an incompatible command")
end

response = Rack::MockRequest.new(Karafka::Web::Pro::Ui::App).get("/consumers/commands/#{valid.offset}")

assert_equal(
  200,
  response.status,
  "GET /consumers/commands/#{valid.offset} response status"
)
incompatible = response.body.scan("Incompatible Command Schema").size

assert_equal(0, incompatible, "The valid command details reported as incompatible")

# The most recent message is the corrupt zlib one, so `recent` must render the incompatible page
response = Rack::MockRequest.new(Karafka::Web::Pro::Ui::App).get("/consumers/commands/recent")

assert_equal(200, response.status, "GET /consumers/commands/recent response status")
incompatible = response.body.include?("Incompatible Command Schema")

assert(incompatible, "The most recent undecodable command not reported as incompatible")
