# frozen_string_literal: true

# Verifies that the Pro subscriptions page orders partitions by LSO state severity:
# active first, then at_risk, then stopped, and the reverse on descending. The sorter reads
# the raw consumer report hashes, which carry no lso_risk_state (the state is computed from
# the offsets), so without materializing the severity rank before sorting the sort silently
# does nothing and the rows keep their report order.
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
    config.client_id = "it-pro-lso-sort-#{SecureRandom.hex(6)}"
  end
end

Karafka::Web.setup do |config|
  config.group_id = "it-pro-lso-sort-web-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.ui.topics.management.active = true
  config.topics.errors.name = "it-pro-lso-sort-errors-#{suffix}"
  config.topics.consumers.reports.name = "it-pro-lso-sort-reports-#{suffix}"
  config.topics.consumers.states.name = "it-pro-lso-sort-states-#{suffix}"
  config.topics.consumers.metrics.name = "it-pro-lso-sort-metrics-#{suffix}"
end

Karafka::Web.enable!

reports_topic = Karafka::Web.config.topics.consumers.reports.name
states_topic = Karafka::Web.config.topics.consumers.states.name

Karafka::Admin.create_topic(reports_topic, 1, 1)
Karafka::Admin.create_topic(states_topic, 1, 1)

# One subscription group with one topic and three partitions, one per LSO state, in an input
# order (0, 1, 2) that is neither the severity order nor its reverse: 0 stopped, 1 active,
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
partition_order = lambda do |direction|
  response = Rack::MockRequest.new(app).get(
    "/consumers/shinra:1:1/subscriptions?sort=lso_risk_state+#{direction}"
  )

  assert_equal(200, response.status, "Subscriptions page sorted #{direction} status")

  response.body.scan(%r{<tr class="[^"]*">\s*<td>\s*(\d+)\s*</td>}).flatten
end

assert_equal(
  %w[1 2 0],
  partition_order.call("asc"),
  "Ascending LSO sort should order partitions active, at_risk, stopped"
)

assert_equal(
  %w[0 2 1],
  partition_order.call("desc"),
  "Descending LSO sort should order partitions stopped, at_risk, active"
)
