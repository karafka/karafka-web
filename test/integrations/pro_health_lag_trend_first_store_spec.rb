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

# Verifies that a partition whose stored lag was not known in the previous statistics does not
# render its whole lag as a trend, on the Health topics page and on the consumer subscriptions
# page, while a known lag change of another partition still does.
#
# Needs Kafka at `KAFKA_BOOTSTRAP_SERVERS` (default: 127.0.0.1:9092) and a Pro license in
# `KARAFKA_PRO_LICENSE_TOKEN`. Without a license it exits 0 unrun, because Pro cannot load
# without one.

require "bundler/setup"
require "securerandom"
require "json"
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
    config.client_id = "it-pro-lag-trend-#{SecureRandom.hex(6)}"
  end
end

Karafka::Web.setup do |config|
  config.group_id = "it-pro-lag-trend-web-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.topics.errors.name = "it-pro-lag-trend-errors-#{suffix}"
  config.topics.consumers.reports.name = "it-pro-lag-trend-reports-#{suffix}"
  config.topics.consumers.states.name = "it-pro-lag-trend-states-#{suffix}"
  config.topics.consumers.metrics.name = "it-pro-lag-trend-metrics-#{suffix}"
end

Karafka::Web.enable!

reports_topic = Karafka::Web.config.topics.consumers.reports.name
states_topic = Karafka::Web.config.topics.consumers.states.name

Karafka::Admin.create_topic(reports_topic, 1, 1)
Karafka::Admin.create_topic(states_topic, 1, 1)

# Partition 0 grew by 7. Partition 1 stored its first offset, so its delta is against `-1`.
report = JSON.parse(
  File.read(File.expand_path("../fixtures/consumers_reports/current.json", __dir__)),
  symbolize_names: true
)

consumer_group = report[:consumer_groups][:example_app6_app]
report[:consumer_groups] = { example_app6_app: consumer_group }
subscription_group = consumer_group[:subscription_groups][:c4ca4238a0b9_0]
consumer_group[:subscription_groups] = { c4ca4238a0b9_0: subscription_group }
subscription_group[:topics] = { default: subscription_group[:topics][:default] }

partitions = subscription_group[:topics][:default][:partitions]
base = partitions[:"0"]
partitions[:"0"] = base.merge(id: 0, lag: 50, lag_d: 7, lag_stored: 50, lag_stored_d: 7)
partitions[:"1"] = base.merge(id: 1, lag: 299, lag_d: 0, lag_stored: 298, lag_stored_d: 299)

# The fixture timestamps are in the future, so the report and the state never expire against
# the liveliness TTL
states = JSON.parse(
  File.read(File.expand_path("../fixtures/consumers_states/current.json", __dir__)),
  symbolize_names: true
)

Karafka.producer.produce_sync(topic: reports_topic, payload: report.to_json)
Karafka.producer.produce_sync(topic: states_topic, payload: states.to_json)

# Values of the table cells that hold only a numeric badge, in render order
badges = lambda do |path|
  response = Rack::MockRequest.new(Karafka::Web::Pro::Ui::App).get(path)

  assert_equal(200, response.status, "GET #{path} response status")

  response.body.scan(%r{<td>\s*<span class="badge [^"]*">\s*(-?\d+)\s*</span>}).flatten
end

assert_equal(%w[7], badges.call("/health/topics"), "Health topic trend")
assert_equal(%w[7 0], badges.call("/consumers/shinra:1:1/subscriptions"), "Partition trends")
