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

# Verifies that the form errors box on the Pro topic forms names the field before each
# contract validation message: the create form reports `partitions_count`, the config form
# `property_value` and the partition increase form `partition_count`, so no message renders
# without its subject.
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
topic_name = "it-pro-form-errors-#{suffix}"

class KarafkaApp < Karafka::App
  setup do |config|
    config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
    config.client_id = "it-pro-form-errors-#{SecureRandom.hex(6)}"
  end
end

Karafka::Web.setup do |config|
  config.group_id = "it-pro-form-errors-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.ui.topics.management.active = true
  config.topics.errors.name = "it-pro-form-errors-errors-#{suffix}"
  config.topics.consumers.reports.name = "it-pro-form-errors-reports-#{suffix}"
  config.topics.consumers.states.name = "it-pro-form-errors-states-#{suffix}"
  config.topics.consumers.metrics.name = "it-pro-form-errors-metrics-#{suffix}"
end

Karafka::Web.enable!

Karafka::Admin.create_topic(topic_name, 1, 1)

app = Karafka::Web::Pro::Ui::App
form_env = {
  "HTTP_SEC_FETCH_SITE" => "same-origin",
  "CONTENT_TYPE" => "application/x-www-form-urlencoded"
}

response = Rack::MockRequest.new(app).post(
  "/topics",
  form_env.merge(input: "topic_name=#{topic_name}&partitions_count=0&replication_factor=1")
)

assert_equal(200, response.status, "Create form re-render status")
create_line = response.body.include?("partitions_count: must be an integer that is 1 or greater")

assert(create_line, "Create form error line should name the partitions_count field")

response = Rack::MockRequest.new(app).put(
  "/topics/#{topic_name}/config/max.message.bytes",
  form_env.merge(input: "property_value=")
)

assert_equal(200, response.status, "Config form re-render status")
config_line = response.body.include?("property_value: must be a non-empty value")

assert(config_line, "Config form error line should name the property_value field")

response = Rack::MockRequest.new(app).put(
  "/topics/#{topic_name}/distribution",
  form_env.merge(input: "partition_count=0")
)

assert_equal(200, response.status, "Increase form re-render status")
increase_line = response.body.include?(
  "partition_count: must be an integer that is 1 or greater"
)

assert(increase_line, "Increase form error line should name the partition_count field")
