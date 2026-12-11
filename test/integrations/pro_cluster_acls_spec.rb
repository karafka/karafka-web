# frozen_string_literal: true

# Verifies that the Pro Cluster ACLs tab renders against a real cluster and shows its single
# neutral empty message when DescribeAcls returns an empty list, which is what a cluster without
# an authorizer (and a user not allowed to describe ACLs) reports with the bundled librdkafka
# (#58157, confluentinc/librdkafka#5654).
#
# Needs Kafka at `KAFKA_BOOTSTRAP_SERVERS` (default: 127.0.0.1:9092) and a Pro license in
# `KARAFKA_PRO_LICENSE_TOKEN`. Without a license it prints a skip notice and passes, because
# Pro cannot load without one.

require "bundler/setup"
require "securerandom"
require "rack/mock"

if ENV["KARAFKA_PRO_LICENSE_TOKEN"].to_s.empty?
  puts "Pro cluster ACLs: SKIPPED (needs KARAFKA_PRO_LICENSE_TOKEN)"
  exit 0
end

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

class KarafkaApp < Karafka::App
  setup do |config|
    config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
    config.client_id = "it-pro-cluster-acls-#{SecureRandom.hex(6)}"
  end
end

Karafka::Web.setup do |config|
  config.group_id = "it-pro-cluster-acls-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.topics.errors.name = "it-pro-cluster-acls-errors-#{suffix}"
  config.topics.consumers.reports.name = "it-pro-cluster-acls-reports-#{suffix}"
  config.topics.consumers.states.name = "it-pro-cluster-acls-states-#{suffix}"
  config.topics.consumers.metrics.name = "it-pro-cluster-acls-metrics-#{suffix}"
end

Karafka::Web.enable!

response = Rack::MockRequest.new(Karafka::Web::Pro::Ui::App).get("/cluster/acls")

assert_equal(200, response.status, "GET /cluster/acls response status\n#{response.body[0, 2_000]}")
assert_equal(
  1,
  response.body.scan("No ACLs to show").size,
  "Neutral empty-state messages on a cluster without an authorizer"
)

puts "Pro cluster ACLs: OK"
