# frozen_string_literal: true

# Verifies that the Partition Update Warning on the Pro topic partition-increase page states that
# new partitions can stay unassigned and links the docs section that explains when.
#
# Needs Kafka at `KAFKA_BOOTSTRAP_SERVERS` (default: 127.0.0.1:9092) and a Pro license in
# `KARAFKA_PRO_LICENSE_TOKEN`. Without a license it passes, because Pro cannot load without one.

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
topic_name = "it-partition-warning-#{suffix}"
partitions = 3

class KarafkaApp < Karafka::App
  setup do |config|
    config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
    config.client_id = "it-partition-warning-#{SecureRandom.hex(6)}"
  end
end

Karafka::Web.setup do |config|
  config.group_id = "it-partition-warning-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.topics.errors.name = "it-partition-warning-errors-#{suffix}"
  config.topics.consumers.reports.name = "it-partition-warning-reports-#{suffix}"
  config.topics.consumers.states.name = "it-partition-warning-states-#{suffix}"
  config.topics.consumers.metrics.name = "it-partition-warning-metrics-#{suffix}"
end

Karafka::Web.enable!

Karafka::Admin.create_topic(topic_name, partitions, 1)

# The partition leaders propagate after the topic name does, so reading the page too early raises
# in the UI as a 404. Wait for the expected partition count instead of racing it.
deadline = Time.now + 30

loop do
  info = Karafka::Admin.cluster_info.topics.find { |topic| topic[:topic_name] == topic_name }
  break if info && info[:partition_count] == partitions

  if Time.now > deadline
    assert(false, "Topic #{topic_name} did not reach #{partitions} partitions in time")
  end

  sleep(0.1)
end

response = Rack::MockRequest.new(Karafka::Web::Pro::Ui::App).get(
  "/topics/#{topic_name}/distribution/edit"
)

assert_equal(
  200,
  response.status,
  "GET /topics/#{topic_name}/distribution/edit returned #{response.status}, expected 200"
)
assert_equal(
  1,
  response.body.scan("new partitions can stay unassigned").size,
  "Bullets about new partitions staying unassigned"
)
assert_equal(
  1,
  response.body.scan(
    "Consumer-Groups-Routing/#new-partitions-and-subscription-groups-with-different-topics"
  ).size,
  "Links to the docs section on new partitions and subscription groups"
)
