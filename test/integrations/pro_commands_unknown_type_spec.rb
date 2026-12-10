# frozen_string_literal: true

# Verifies that the Pro commands index lists a commands topic message whose type the current
# version does not know as an incompatible row instead of failing with 500. A request-shaped
# message of an unknown type has no process details, and reading them used to crash the row.
#
# Needs Kafka at `KAFKA_BOOTSTRAP_SERVERS` (default: 127.0.0.1:9092) and a Pro license in
# `KARAFKA_PRO_LICENSE_TOKEN`. Without a license it prints a skip notice and passes, because
# Pro cannot load without one.

require "bundler/setup"
require "securerandom"
require "rack/mock"

if ENV["KARAFKA_PRO_LICENSE_TOKEN"].to_s.empty?
  puts "Pro commands unknown type: SKIPPED (needs KARAFKA_PRO_LICENSE_TOKEN)"
  exit 0
end

# Karafka picks Pro up while it loads, so the license has to be set before we require it
module Karafka
  License = Module.new do
    def self.token
      ENV.fetch("KARAFKA_PRO_LICENSE_TOKEN")
    end

    # Only the token is verified. The version is required to exist, like in the test suite, where
    # CI does not set it either.
    def self.version
      ENV.fetch("KARAFKA_PRO_LICENSE_VERSION", "0")
    end
  end
end

require "karafka"
require "karafka/web"
require_relative "helper"

include IntegrationHelper

suffix = SecureRandom.hex(6)
commands_topic = "it-pro-commands-unknown-type-#{suffix}"

class KarafkaApp < Karafka::App
  setup do |config|
    config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
    config.client_id = "it-pro-commands-unknown-type-#{SecureRandom.hex(6)}"
  end
end

Karafka::Web.setup do |config|
  config.group_id = "it-pro-commands-unknown-type-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.topics.errors.name = "it-pro-commands-unknown-type-errors-#{suffix}"
  config.topics.consumers.reports.name = "it-pro-commands-unknown-type-reports-#{suffix}"
  config.topics.consumers.states.name = "it-pro-commands-unknown-type-states-#{suffix}"
  config.topics.consumers.metrics.name = "it-pro-commands-unknown-type-metrics-#{suffix}"
  config.topics.consumers.commands.name = commands_topic
end

Karafka::Web.enable!

Karafka::Admin.create_topic(commands_topic, 1, 1)

schema_version = Karafka::Web::Pro::Commanding::Dispatcher::SCHEMA_VERSION
dispatched_at = Time.now.to_f

# A result of a known type, so we know the page still renders the commands we understand
Karafka.producer.produce_sync(
  topic: commands_topic,
  key: "550e8400-e29b-41d4-a716-446655440005",
  payload: {
    schema_version: schema_version,
    type: "result",
    id: "550e8400-e29b-41d4-a716-446655440005",
    command: { name: "consumers.trace" },
    result: {},
    dispatched_at: dispatched_at,
    process: { id: "shinra:397793:6fa3f39acf46" }
  }.to_json
)

# A request-shaped message of a type we do not know. It has no process details.
Karafka.producer.produce_sync(
  topic: commands_topic,
  key: "550e8400-e29b-41d4-a716-446655440006",
  payload: {
    schema_version: schema_version,
    type: "unknown",
    id: "550e8400-e29b-41d4-a716-446655440006",
    command: { name: "consumers.unknown" },
    dispatched_at: dispatched_at,
    matchers: {}
  }.to_json
)

response = Rack::MockRequest.new(Karafka::Web::Pro::Ui::App).get("/consumers/commands")

assert_equal(200, response.status, "GET /consumers/commands response status\n#{response.body[0, 2_000]}")
# Each row we expect, so a failure shows which one the page is missing
assert_equal(
  1,
  response.body.scan("Incompatible command schema.").size,
  "Rows reported as incompatible"
)
assert_equal(
  1,
  response.body.scan("process_id:shinra:397793:6fa3f39acf46").size,
  "Rows of the known result"
)

puts "Pro commands unknown type: OK"
