# frozen_string_literal: true

# Verifies that the Status page reports routing topics missing from the cluster even when nothing
# reports to the Web UI. The check needs only cluster metadata, so a halted consumers reporting
# chain must not stop it: a routed topic absent from Kafka is often why nothing reports. It lists
# only the user's own topics, because the Web UI ones belong to the topics check.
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
web_topics = [
  "it-status-routing-errors-#{suffix}",
  "it-status-routing-reports-#{suffix}",
  "it-status-routing-states-#{suffix}",
  "it-status-routing-metrics-#{suffix}",
  "it-status-routing-commands-#{suffix}"
]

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

not_located = "were not located in the Kafka cluster"

# The list of topics the routing topics presence warning renders
routing_list = lambda do |body|
  body[/#{Regexp.escape(not_located)}.*?<\/ul>/m].to_s
end

# Each check on the page with its alert type (secondary when halted, warning for the routing
# topics presence), so a failure shows how every check ended
page_checks = lambda do |body|
  body.scan(%r{class="alert(?:-box)? alert(?:-box)?-(\w+)".*?<span>\s*(.*?)\s*</span>}m)
    .map { |type, title| "#{title}: #{type}" }
    .join("\n")
end

# Fresh setup: the Web UI topics do not exist yet, so the topics check fails and halts the whole
# consumers reporting chain. The user topic is still reported, and none of our own topics are.
response = Rack::MockRequest.new(Karafka::Web::App).get("/status")

assert_equal(200, response.status, "GET /status response status\n#{response.body[0, 2_000]}")

body = response.body
checks = page_checks.call(body)
halted_by_topics = "Not checked: <strong>Web UI topics presence</strong> must pass first."

assert_equal(11, body.scan(halted_by_topics).size, "Checks halted by the topics check\n#{checks}")
assert_equal(1, body.scan(not_located).size, "Routing topics presence warning\n#{checks}")
assert_equal(1, routing_list.call(body).scan(missing_topic).size, "The user topic in the warning\n#{checks}")

web_topics.each do |name|
  assert_equal(0, routing_list.call(body).scan(name).size, "Our own topic in the warning\n#{checks}")
end

# Installed but with no `karafka server`: the Web UI topics exist but nothing reports to them, so
# the consumers reporting chain halts on the missing initial state.
web_topics.each { |name| Karafka::Admin.create_topic(name, 1, 1) }

response = Rack::MockRequest.new(Karafka::Web::App).get("/status")

assert_equal(200, response.status, "GET /status response status\n#{response.body[0, 2_000]}")

body = response.body
checks = page_checks.call(body)
halted_by_state = "Not checked: <strong>Initial consumers state</strong> must pass first."

assert_equal(7, body.scan(halted_by_state).size, "Checks halted by the initial consumers state\n#{checks}")
assert_equal(1, body.scan(not_located).size, "Routing topics presence warning\n#{checks}")
assert_equal(1, routing_list.call(body).scan(missing_topic).size, "The user topic in the warning\n#{checks}")
