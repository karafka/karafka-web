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

# Verifies that the Pro subscriptions page does not offer a sort by LSO state: the LSO column
# header carries no sort link, and old URLs that still ask for that sort answer 200 with the
# partitions in their report order. The LSO state is computed from the offsets and is not a
# stored report field, so the sorter cannot order the raw report hashes by it.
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
    config.client_id = "it-pro-lso-no-sort-#{SecureRandom.hex(6)}"
  end
end

Karafka::Web.setup do |config|
  config.group_id = "it-pro-lso-no-sort-web-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.ui.topics.management.active = true
  config.topics.errors.name = "it-pro-lso-no-sort-errors-#{suffix}"
  config.topics.consumers.reports.name = "it-pro-lso-no-sort-reports-#{suffix}"
  config.topics.consumers.states.name = "it-pro-lso-no-sort-states-#{suffix}"
  config.topics.consumers.metrics.name = "it-pro-lso-no-sort-metrics-#{suffix}"
end

Karafka::Web.enable!

reports_topic = Karafka::Web.config.topics.consumers.reports.name
states_topic = Karafka::Web.config.topics.consumers.states.name

Karafka::Admin.create_topic(reports_topic, 1, 1)
Karafka::Admin.create_topic(states_topic, 1, 1)

# One subscription group with one topic and three partitions, one per LSO state, in an input
# order (0, 1, 2) that is neither the severity order of the states nor its reverse, so a
# working sort would render a different order than no sorting: 0 stopped, 1 active,
# 2 at_risk. The states come from the offsets: a stopped partition is behind the high
# watermark, its LSO has not moved for longer than the threshold and it is already at its
# LSO; an at_risk one is behind and stuck but still has work before its LSO; an active one
# has caught up with the high watermark.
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
partitions[:"0"] = base.merge(
  id: 0, ls_offset: 100, hi_offset: 200, ls_offset_fd: 400_000, committed_offset: 100
)
partitions[:"1"] = base.merge(
  id: 1, ls_offset: 200, hi_offset: 200, ls_offset_fd: 400_000, committed_offset: 100
)
partitions[:"2"] = base.merge(
  id: 2, ls_offset: 100, hi_offset: 200, ls_offset_fd: 400_000, committed_offset: 50
)

# The fixture timestamps are in the future, so the report and the state never expire against
# the liveliness TTL
states = JSON.parse(
  File.read(File.expand_path("../fixtures/consumers_states/current.json", __dir__)),
  symbolize_names: true
)

Karafka.producer.produce_sync(topic: reports_topic, payload: report.to_json)
Karafka.producer.produce_sync(topic: states_topic, payload: states.to_json)

app = Karafka::Web::Pro::Ui::App

# Partition ids in the first column of each rendered row, in render order
partition_order = lambda do |query|
  response = Rack::MockRequest.new(app).get("/consumers/shinra:1:1/subscriptions#{query}")

  assert_equal(200, response.status, "Subscriptions page #{query.inspect} status")

  response.body.scan(%r{<tr class="[^"]*">\s*<td>\s*(\d+)\s*</td>}).flatten
end

response = Rack::MockRequest.new(app).get("/consumers/shinra:1:1/subscriptions")

assert_equal(200, response.status, "Subscriptions page status")

lso_header = response.body.include?("<th>LSO</th>")

assert(lso_header, "The LSO column header should still render")

no_lso_link = !response.body.include?("sort=lso_risk_state")

assert(no_lso_link, "The LSO column should offer no sort link")

other_links = response.body.include?("sort=lag_hybrid+desc")

assert(other_links, "Other columns should keep their sort links")

assert_equal(
  %w[0 1 2],
  partition_order.call(""),
  "Without sorting, partitions should render in the report order"
)

assert_equal(
  %w[0 1 2],
  partition_order.call("?sort=lso_risk_state+asc"),
  "An old ascending LSO sort URL should answer 200 with the report order"
)

assert_equal(
  %w[0 1 2],
  partition_order.call("?sort=lso_risk_state+desc"),
  "An old descending LSO sort URL should answer 200 with the report order"
)
