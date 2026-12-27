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

# Verifies that the Pro Virtual Partitions (Consumer Groups) topic tab estimates a topic with keyed
# messages and that a run stopped by the time limit in the middle of the read still returns the
# page with a notice instead of blocking the request.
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
topic_name = "it-pro-vp-#{suffix}"

class KarafkaApp < Karafka::App
  setup do |config|
    config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
    config.client_id = "it-pro-vp-#{SecureRandom.hex(6)}"
  end
end

Karafka::Web.setup do |config|
  config.group_id = "it-pro-vp-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.topics.errors.name = "it-pro-vp-errors-#{suffix}"
  config.topics.consumers.reports.name = "it-pro-vp-reports-#{suffix}"
  config.topics.consumers.states.name = "it-pro-vp-states-#{suffix}"
  config.topics.consumers.metrics.name = "it-pro-vp-metrics-#{suffix}"
end

Karafka::Web.enable!

Karafka::Admin.create_topic(topic_name, 2, 1)

200_000.times.each_slice(10_000) do |slice|
  messages = slice.map do |i|
    { topic: topic_name, payload: "payload", key: "key-#{i % 100}", partition: i % 2 }
  end

  Karafka.producer.produce_many_sync(messages)
end

vp_config = Karafka::Web.config.ui.topics.consumer_groups.virtual_partitions

estimate = lambda do |sample_size|
  path = "/topics/#{topic_name}/consumer_groups/virtual_partitions"
  query = "concurrency=5&distribution=consistent&batch_size=100&sample_size=#{sample_size}"

  request = Thread.new do
    Rack::MockRequest.new(Karafka::Web::Pro::Ui::App).get("#{path}?#{query}")
  end

  unless request.join(30)
    warn "FAILED: Estimation request should not block"
    # A regular exit would wait for the request blocked in librdkafka
    exit!(1)
  end

  request.value
end

response = estimate.call(1_000)

assert_equal(200, response.status, "Estimation response status")
verdict_shown = response.body.include?("Verdict:")
messages_shown = response.body.include?("Messages: 2 000")

assert(verdict_shown, "Estimation should show the verdict")
assert(messages_shown, "Estimation should sample both partitions")

default_timeout = vp_config.timeout
# Enough to start the read, not enough to read 200 000 messages
vp_config.timeout = 500

response = estimate.call(100_000)

assert_equal(200, response.status, "Timed out estimation response status")
notice_shown = response.body.include?("The estimation did not finish within the time limit")

assert(notice_shown, "Timed out estimation should show the notice")

vp_config.timeout = default_timeout

response = estimate.call(1_000)

verdict_shown = response.body.include?("Verdict:")

assert(verdict_shown, "Estimation after a timed out one should work")
