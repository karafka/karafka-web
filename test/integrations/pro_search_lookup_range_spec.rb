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

# Verifies that the Pro Explorer search Lookup Range shows durations just under a minute, an
# hour or a day in their own unit: 59.5 seconds, 59.99 minutes and 24.0 hours, and not as
# days, and that a negative range from out-of-order message timestamps keeps its sign in the
# unit of its absolute value: -30.0 seconds, not -0.0 days.
#
# Needs Kafka at `KAFKA_BOOTSTRAP_SERVERS` (default: 127.0.0.1:9092) and a Pro license in
# `KARAFKA_PRO_LICENSE_TOKEN`. Without a license it exits 0 unrun, because Pro cannot load
# without one.

require "bundler/setup"
require "securerandom"
require "uri"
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

class KarafkaApp < Karafka::App
  setup do |config|
    config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
    config.client_id = "it-pro-search-lookup-#{SecureRandom.hex(6)}"
  end
end

Karafka::Web.setup do |config|
  config.group_id = "it-pro-search-lookup-web-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.topics.errors.name = "it-pro-search-lookup-errors-#{suffix}"
  config.topics.consumers.reports.name = "it-pro-search-lookup-reports-#{suffix}"
  config.topics.consumers.states.name = "it-pro-search-lookup-states-#{suffix}"
  config.topics.consumers.metrics.name = "it-pro-search-lookup-metrics-#{suffix}"
end

Karafka::Web.enable!

Karafka::Admin.create_topic(Karafka::Web.config.topics.consumers.reports.name, 1, 1)
Karafka::Admin.create_topic(Karafka::Web.config.topics.consumers.states.name, 1, 1)

search_topic = "it-pro-search-lookup-#{suffix}"

Karafka::Admin.create_topic(search_topic, 4, 1)

# Two messages per partition, the second one timed just under the next unit boundary from the
# first, except partition 3 where the second one is 30 seconds before the first, as producers
# can set timestamps themselves. The Lookup Range of a partition is the difference between the
# timestamps of the first and the last message the search checked there. All timestamps are in
# the past, so the broker never logs a future timestamp.
base_ms = ((Time.now.to_f - 86_400) * 1_000).to_i
gaps_ms = { 0 => 59_500, 1 => 3_599_500, 2 => 86_399_500, 3 => -30_000 }

gaps_ms.each do |partition, gap_ms|
  Karafka.producer.produce_sync(
    topic: search_topic,
    payload: "needle #{partition} first",
    partition: partition,
    timestamp: base_ms
  )

  Karafka.producer.produce_sync(
    topic: search_topic,
    payload: "needle #{partition} last",
    partition: partition,
    timestamp: base_ms + gap_ms
  )
end

query = URI.encode_www_form(
  "search[phrase]" => "needle",
  "search[matcher]" => "Raw payload includes",
  "search[partitions][]" => %w[0 1 2 3],
  "search[offset_type]" => "latest",
  "search[offset]" => "0",
  "search[timestamp]" => "0",
  "search[limit]" => "1000"
)

response = Rack::MockRequest
  .new(Karafka::Web::Pro::Ui::App)
  .get("/explorer/#{search_topic}/search?#{query}")

assert_equal(200, response.status, "Explorer search page status")

# Each Lookup Range cell shows the value after a span title carrying the raw seconds, so
# matching title and value together pins the rendered unit and not just the title
seconds_range = response.body.match?(%r{title="59\.5 seconds">\s*59\.5 seconds\s*<})

assert(seconds_range, "Partition 0 Lookup Range should read 59.5 seconds")

minutes_range = response.body.match?(%r{title="3599\.5 seconds">\s*59\.99 minutes\s*<})

assert(minutes_range, "Partition 1 Lookup Range should read 59.99 minutes")

hours_range = response.body.match?(%r{title="86399\.5 seconds">\s*24\.0 hours\s*<})

assert(hours_range, "Partition 2 Lookup Range should read 24.0 hours")

negative_range = response.body.match?(%r{title="-30\.0 seconds">\s*-30\.0 seconds\s*<})

assert(negative_range, "Partition 3 Lookup Range should read -30.0 seconds")

no_seconds_fallthrough = !response.body.include?("0.0 days")

assert(no_seconds_fallthrough, "No Lookup Range should fall through to 0.0 days")

no_minutes_fallthrough = !response.body.include?("0.04 days")

assert(no_minutes_fallthrough, "No Lookup Range should fall through to 0.04 days")

no_negative_fallthrough = !response.body.include?("-0.0 days")

assert(no_negative_fallthrough, "No Lookup Range should fall through to -0.0 days")
