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

# Verifies the Pro Explorer on offsets that hold no message or do not exist: the topic view does
# not repeat a message on the next page when that page ends on a transaction marker, the partition
# view shows the nearest page for an offset that was removed or not yet written, and the search
# from an offset skips partitions that end before it and reads past a message with a timestamp
# later than the clock of the Web UI host.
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
pages_topic = "it-pro-explorer-offsets-pages-#{suffix}"
search_topic = "it-pro-explorer-offsets-search-#{suffix}"

class KarafkaApp < Karafka::App
  setup do |config|
    config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
    config.client_id = "it-pro-explorer-offsets-#{SecureRandom.hex(6)}"
  end
end

Karafka::Web.setup do |config|
  config.group_id = "it-pro-explorer-offsets-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.topics.errors.name = "it-pro-explorer-offsets-errors-#{suffix}"
  config.topics.consumers.reports.name = "it-pro-explorer-offsets-reports-#{suffix}"
  config.topics.consumers.states.name = "it-pro-explorer-offsets-states-#{suffix}"
  config.topics.consumers.metrics.name = "it-pro-explorer-offsets-metrics-#{suffix}"
end

Karafka::Web.enable!

Karafka::Admin.create_topic(pages_topic, 1, 1)
Karafka::Admin.create_topic(search_topic, 2, 1)

# Right after the creation the broker may not lead all the partitions yet
ready = false
deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 30

until ready || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
  begin
    Karafka::Admin.read_watermark_offsets(pages_topic => [0], search_topic => [0, 1])
    ready = true
  rescue Rdkafka::RdkafkaError
    sleep(0.2)
  end
end

assert(ready, "Topic partitions should be ready within 30 seconds")

transactional = WaterDrop::Producer.new do |config|
  config.kafka = {
    "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092"),
    "transactional.id": "it-pro-explorer-offsets-#{suffix}"
  }
end

# Offsets 0-23 and 26-50 are messages, 24 is a transactional message and 25 its marker, so the
# second page of 25 offsets (1-25) ends on the marker
Karafka.producer.produce_many_sync(Array.new(24) { { topic: pages_topic, partition: 0, payload: "1" } })
transactional.transaction do
  transactional.produce_sync(topic: pages_topic, partition: 0, payload: "1")
end

# The broker may write the marker after the transaction call ends, so without waiting the next
# messages could get its offset
marker_written = false
deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 30

until marker_written || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
  marker_written = Karafka::Admin.read_watermark_offsets(pages_topic, 0).last == 26
  sleep(0.1) unless marker_written
end

assert(marker_written, "Transaction marker should be written within 30 seconds")

Karafka.producer.produce_many_sync(Array.new(25) { { topic: pages_topic, partition: 0, payload: "1" } })
transactional.close

request = Rack::MockRequest.new(Karafka::Web::Pro::Ui::App)

shown_offsets = lambda do |path|
  response = request.get(path)

  assert_equal(200, response.status, "#{path} status")

  response.body.scan(%r{/explorer/topics/#{pages_topic}/0/(\d+)"}).flatten.uniq.map(&:to_i)
end

topic_path = "/explorer/topics/#{pages_topic}"

assert_equal((26..50).to_a.reverse, shown_offsets.call(topic_path), "Topic first page")
assert_equal((1..24).to_a.reverse, shown_offsets.call("#{topic_path}?page=2"), "Topic second page")

Karafka::Admin.delete_records(pages_topic => [{ partition: 0, offset: 26 }])
Karafka.producer.produce_many_sync(Array.new(9) { { topic: pages_topic, partition: 0, payload: "1" } })

oldest = shown_offsets.call("#{topic_path}/0?offset=0")
latest = shown_offsets.call("#{topic_path}/0?offset=1000")

assert_equal((26..50).to_a.reverse, oldest, "Partition page for a removed offset")
assert_equal((35..59).to_a.reverse, latest, "Partition page for an offset above the last one")

now = Time.now

[now - 7_200, now - 7_200, now - 60, now - 7_200].each do |timestamp|
  Karafka.producer.produce_sync(
    topic: search_topic, partition: 0, payload: "needle", timestamp: timestamp
  )
end
Karafka.producer.produce_sync(topic: search_topic, partition: 1, payload: "needle")

# The Web UI host clock is an hour behind the one of the producer. We do not send messages from the
# future instead, because the broker logs warnings about them.
producer_clock = Time.method(:now)
Time.define_singleton_method(:now) { |**options| producer_clock.call(**options) - 3_600 }

search = {
  matcher: "Raw payload includes",
  phrase: "needle",
  limit: 1_000,
  partitions: %w[all],
  offset_type: "offset",
  offset: 1
}
query = Rack::Utils.build_nested_query(search: search)
response = request.get("/explorer/#{search_topic}/search?#{query}")
found = response.body.scan(%r{/explorer/topics/#{search_topic}/(\d+)/(\d+)"}).uniq.sort

assert_equal(200, response.status, "Search status")
assert_equal([%w[0 1], %w[0 2], %w[0 3]], found, "Messages found from the offset 1")
