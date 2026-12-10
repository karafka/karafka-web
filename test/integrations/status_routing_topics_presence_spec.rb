# frozen_string_literal: true

# Verifies that the Status page reports routing topics missing from the cluster even when nothing
# reports to the Web UI. The check needs only cluster metadata, so a halted consumers reporting
# chain must not stop it: a routed topic absent from Kafka is often why nothing reports.
#
# Needs Kafka at `KAFKA_BOOTSTRAP_SERVERS` (default: 127.0.0.1:9092).

require "bundler/setup"
require "securerandom"
require "rack/mock"
require "karafka"
require "karafka/web"
require_relative "helper"

include IntegrationHelper

suffix = SecureRandom.hex(6)
missing_topic = "it-status-routing-missing-#{suffix}"

class KarafkaApp < Karafka::App
  setup do |config|
    config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
    config.client_id = "it-status-routing-#{SecureRandom.hex(6)}"
  end
end

no_op_consumer = Class.new(Karafka::BaseConsumer) do
  def consume
  end
end

Karafka::App.routes.draw do
  topic missing_topic do
    consumer no_op_consumer
  end
end

Karafka::Web.setup do |config|
  config.group_id = "it-status-routing-web-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.topics.errors.name = "it-status-routing-errors-#{suffix}"
  config.topics.consumers.reports.name = "it-status-routing-reports-#{suffix}"
  config.topics.consumers.states.name = "it-status-routing-states-#{suffix}"
  config.topics.consumers.metrics.name = "it-status-routing-metrics-#{suffix}"
  config.topics.consumers.commands.name = "it-status-routing-commands-#{suffix}"
end

Karafka::Web.enable!

# Web UI topics as after `karafka-web install`. With no `karafka server` running, nothing reports
# to them, so the consumers reporting chain halts on the missing initial state.
[
  Karafka::Web.config.topics.errors.name,
  Karafka::Web.config.topics.consumers.reports.name,
  Karafka::Web.config.topics.consumers.states.name,
  Karafka::Web.config.topics.consumers.metrics.name,
  Karafka::Web.config.topics.consumers.commands.name
].each { |name| Karafka::Admin.create_topic(name, 1, 1) }

response = Rack::MockRequest.new(Karafka::Web::App).get("/status")

assert_equal(200, response.status, "GET /status response status\n#{response.body[0, 2_000]}")

body = response.body
halted = "Not checked: <strong>Initial consumers state</strong> must pass first."
not_located = "were not located in the Kafka cluster"

# Each check on the page with its alert type (secondary when halted, warning for the routing
# topics presence), so a failure shows how every check ended
checks = body.scan(%r{class="alert(?:-box)? alert(?:-box)?-(\w+)".*?<span>\s*(.*?)\s*</span>}m)
  .map { |type, title| "#{title}: #{type}" }
  .join("\n")

assert_equal(7, body.scan(halted).size, "Checks halted by the initial consumers state\n#{checks}")
assert_equal(1, body.scan(not_located).size, "Routing topics presence warning\n#{checks}")
assert_equal(1, body.scan(missing_topic).size, "The missing routed topic name\n#{checks}")
