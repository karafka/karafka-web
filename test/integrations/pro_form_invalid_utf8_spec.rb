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

# Verifies that a Web UI request holding invalid UTF-8 in its parameters gets a 400 page
# instead of a 500: the Pro topic create form refuses an invalid name and an invalid partitions
# count without creating anything, the publish form refuses an invalid partition, the listing
# filters refuse invalid bytes, a valid non-ASCII name still only reaches the normal validation,
# and the publish form still produces a binary (invalid UTF-8) payload and header verbatim
# because Kafka payloads and headers are binary.
#
# Needs Kafka at `KAFKA_BOOTSTRAP_SERVERS` (default: 127.0.0.1:9092) and a Pro license in
# `KARAFKA_PRO_LICENSE_TOKEN`. Without a license it exits 0 unrun, because Pro cannot load
# without one.

require "bundler/setup"
require "securerandom"
require "rack/mock"

if ENV["KARAFKA_PRO_LICENSE_TOKEN"].to_s.empty?
  exit 0
end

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
topic_name = "it-pro-form-invalid-utf8-#{suffix}"
publish_topic = "it-pro-form-invalid-utf8-pub-#{suffix}"

class KarafkaApp < Karafka::App
  setup do |config|
    config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
    config.client_id = "it-pro-form-invalid-utf8-#{SecureRandom.hex(6)}"
  end
end

Karafka::Web.setup do |config|
  config.group_id = "it-pro-form-invalid-utf8-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.ui.topics.management.active = true
  config.topics.errors.name = "it-pro-form-invalid-utf8-errors-#{suffix}"
  config.topics.consumers.reports.name = "it-pro-form-invalid-utf8-reports-#{suffix}"
  config.topics.consumers.states.name = "it-pro-form-invalid-utf8-states-#{suffix}"
  config.topics.consumers.metrics.name = "it-pro-form-invalid-utf8-metrics-#{suffix}"
end

Karafka::Web.enable!

Karafka::Admin.create_topic(topic_name, 1, 1)
Karafka::Admin.create_topic(publish_topic, 1, 1)

app = Karafka::Web::Pro::Ui::App
form_env = {
  "HTTP_SEC_FETCH_SITE" => "same-origin",
  "CONTENT_TYPE" => "application/x-www-form-urlencoded"
}

invalid_name = (+"bad\xFFname").force_encoding("UTF-8")
invalid_count = (+"3\xFF").force_encoding("UTF-8")
binary_payload = (+"bin\xFFary").force_encoding("UTF-8")

response = Rack::MockRequest.new(app).post(
  "/topics",
  form_env.merge(
    input: Rack::Utils.build_nested_query(
      topic_name: invalid_name, partitions_count: "1", replication_factor: "1"
    )
  )
)

assert_equal(400, response.status, "Create form status with an invalid UTF-8 name")

name_page = response.body.include?("Bad request.")

assert(name_page, "The 400 page should render for the invalid UTF-8 name")

cluster_topics = Karafka::Admin.cluster_info.topics.map { |t| t[:topic_name] }
created = cluster_topics.count { |name| name == invalid_name }

assert_equal(0, created, "No topic should have been created from the invalid UTF-8 name")

response = Rack::MockRequest.new(app).post(
  "/topics",
  form_env.merge(
    input: Rack::Utils.build_nested_query(
      topic_name: "#{topic_name}-ok", partitions_count: invalid_count, replication_factor: "1"
    )
  )
)

assert_equal(400, response.status, "Create form status with an invalid UTF-8 partitions count")

count_page = response.body.include?("Bad request.")

assert(count_page, "The 400 page should render for the invalid UTF-8 partitions count")

created = Karafka::Admin.cluster_info.topics.count { |t| t[:topic_name] == "#{topic_name}-ok" }

assert_equal(0, created, "No topic should have been created from the invalid UTF-8 count")

response = Rack::MockRequest.new(app).post(
  "/topics",
  form_env.merge(
    input: Rack::Utils.build_nested_query(
      topic_name: "żółw", partitions_count: "1", replication_factor: "1"
    )
  )
)

assert_equal(200, response.status, "Create form status with a valid non-ASCII name")

ascii_error = response.body.include?("contain only letters")

assert(
  ascii_error,
  "Create form should reject a valid non-ASCII name with the normal validation error"
)

response = Rack::MockRequest.new(app).post(
  "/explorer/messages/#{publish_topic}/publish",
  form_env.merge(input: Rack::Utils.build_nested_query(payload: binary_payload))
)

assert_equal(302, response.status, "Publish status with a binary payload")

message = nil
deadline = Time.now + 30

while message.nil? && Time.now < deadline
  message = Karafka::Admin.read_topic(publish_topic, 0, 1).first
  sleep(0.5) if message.nil?
end

assert(message, "The binary payload message should reach the topic")
assert_equal(
  binary_payload.b,
  message.raw_payload.b,
  "The binary payload should be produced verbatim, without scrubbing"
)

response = Rack::MockRequest.new(app).post(
  "/explorer/messages/#{publish_topic}/publish",
  form_env.merge(
    input: Rack::Utils.build_nested_query(payload: "ok", partition: (+"0\xFF").force_encoding("UTF-8"))
  )
)

assert_equal(400, response.status, "Publish status with an invalid UTF-8 partition")

partition_page = response.body.include?("Bad request.")

assert(partition_page, "The 400 page should render for the invalid UTF-8 partition")

response = Rack::MockRequest.new(app).post(
  "/explorer/messages/#{publish_topic}/publish",
  form_env.merge(
    input: Rack::Utils.build_nested_query(
      payload: "ok", headers: (+"source: web\xFF").force_encoding("UTF-8")
    )
  )
)

assert_equal(302, response.status, "Publish status with an invalid UTF-8 header value")

message = nil
deadline = Time.now + 30

while message.nil? && Time.now < deadline
  message = Karafka::Admin.read_topic(publish_topic, 0, 1).first
  sleep(0.5) if message.nil?
end

assert(message, "The message with the binary header should reach the topic")

header = message.headers&.find { |name, _| name.b == "source".b }

assert(header, "The produced message should carry the header with the invalid bytes")

assert_equal(
  "web\xFF".b,
  header.last.b,
  "The header bytes should be produced verbatim, without scrubbing"
)

filter_query = Rack::Utils.build_nested_query(filter: (+"\xFF").force_encoding("UTF-8"))

response = Rack::MockRequest.new(app).get(
  "/topics?#{filter_query}",
  "HTTP_SEC_FETCH_SITE" => "same-origin"
)

assert_equal(400, response.status, "Topics listing status with an invalid UTF-8 filter")

filter_page = response.body.include?("Bad request.")

assert(filter_page, "The 400 page should render for the invalid UTF-8 filter")

field_query = Rack::Utils.build_nested_query(
  filter: { field: "id", value: (+"\xFF").force_encoding("UTF-8") }
)

response = Rack::MockRequest.new(app).get(
  "/topics?#{field_query}",
  "HTTP_SEC_FETCH_SITE" => "same-origin"
)

assert_equal(400, response.status, "Topics listing status with an invalid UTF-8 field filter")

field_page = response.body.include?("Bad request.")

assert(field_page, "The 400 page should render for the invalid UTF-8 field filter")
