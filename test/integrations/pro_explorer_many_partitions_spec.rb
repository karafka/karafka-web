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

# Verifies that the Pro Explorer reaches the data of a topic with more partitions than fit on a
# page: the Next links lead from the first page to every message, and the topic-wide recent view
# shows the newest message also when it is in one of the last partitions.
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
topic_name = "it-pro-explorer-partitions-#{suffix}"

class KarafkaApp < Karafka::App
  setup do |config|
    config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
    config.client_id = "it-pro-explorer-partitions-#{SecureRandom.hex(6)}"
  end
end

Karafka::Web.setup do |config|
  config.group_id = "it-pro-explorer-partitions-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.topics.errors.name = "it-pro-explorer-partitions-errors-#{suffix}"
  config.topics.consumers.reports.name = "it-pro-explorer-partitions-reports-#{suffix}"
  config.topics.consumers.states.name = "it-pro-explorer-partitions-states-#{suffix}"
  config.topics.consumers.metrics.name = "it-pro-explorer-partitions-metrics-#{suffix}"
end

Karafka::Web.enable!

Karafka::Admin.create_topic(topic_name, 30, 1)

# Right after the creation the broker may not lead all the partitions yet
ready = false
deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 30

until ready || Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
  begin
    Karafka::Admin.read_watermark_offsets(topic_name => (0..29).to_a)
    ready = true
  rescue Rdkafka::RdkafkaError
    sleep(0.2)
  end
end

assert(ready, "Topic partitions should be ready within 30 seconds")

Karafka.producer.produce_many_sync(
  Array.new(5) { |i| { topic: topic_name, partition: 0, payload: i.to_s } }
)
Karafka.producer.produce_many_sync(
  Array.new(60) { |i| { topic: topic_name, partition: 29, payload: i.to_s } }
)

request = Rack::MockRequest.new(Karafka::Web::Pro::Ui::App)
message_link = %r{/explorer/topics/#{topic_name}/(\d+)/(\d+)"}
messages = []
page = 1

while page
  response = request.get("/explorer/topics/#{topic_name}?page=#{page}")

  assert_equal(200, response.status, "Topic page #{page} status")

  messages.concat(response.body.scan(message_link).uniq)
  next_page = response.body[/page=(\d+)">\s*<span>Next/, 1].to_i
  page = (next_page > page) ? next_page : nil
end

expected = Array.new(5) { |i| ["0", i.to_s] } + Array.new(60) { |i| ["29", i.to_s] }

assert_equal(expected.sort, messages.sort, "Messages reached by the Next links")

response = request.get("/explorer/topics/#{topic_name}/recent")

assert_equal(200, response.status, "Topic recent status")
newest_shown = response.body.include?("/explorer/topics/#{topic_name}/29/59")

assert(newest_shown, "Topic recent should show the newest message from the last partition")
