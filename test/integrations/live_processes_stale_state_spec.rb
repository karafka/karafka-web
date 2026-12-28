# frozen_string_literal: true

# Verifies that the Web UI keeps listing the processes that still report when the process that
# materialized the state was killed: every process in the last state is beyond the ttl, while one
# of them has fresh reports. The killed one must not be listed and the Status page must report the
# state lag.
#
# Needs Kafka at `KAFKA_BOOTSTRAP_SERVERS` (default: 127.0.0.1:9092).

require "bundler/setup"
require "securerandom"
require "rack/mock"
require "json"
require "karafka"
require "karafka/web"
require_relative "helper"

include IntegrationHelper

suffix = SecureRandom.hex(6)

class KarafkaApp < Karafka::App
  setup do |config|
    config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
    config.client_id = "it-stale-state-#{SecureRandom.hex(6)}"
  end
end

names = %w[errors reports states metrics commands].to_h do |name|
  [name, "it-stale-state-#{name}-#{suffix}"]
end

Karafka::Web.setup do |config|
  config.group_id = "it-stale-state-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.topics.errors.name = names["errors"]
  config.topics.consumers.reports.name = names["reports"]
  config.topics.consumers.states.name = names["states"]
  config.topics.consumers.metrics.name = names["metrics"]
  config.topics.consumers.commands.name = names["commands"]
end

Karafka::Web.enable!

names.each_value { |name| Karafka::Admin.create_topic(name, 1, 1) }

def fixture(name)
  path = File.expand_path("../fixtures/#{name}/current.json", __dir__)
  JSON.parse(File.read(path), symbolize_names: true)
end

def produce(topic, key, payload)
  Karafka::Web.producers.acked.produce_sync(topic: topic, key: key, payload: payload.to_json)
end

now = Time.now.to_f
# Beyond the default ttl of 30 seconds
frozen_at = now - 35

[
  ["killed:1:1", frozen_at],
  ["alive:2:2", frozen_at],
  ["alive:2:2", now]
].each do |process_id, dispatched_at|
  report = fixture("consumers_reports")
  report[:dispatched_at] = dispatched_at
  report[:process][:id] = process_id
  produce(names["reports"], process_id, report)
end

state = fixture("consumers_states")
state[:dispatched_at] = frozen_at
state[:processes] = {
  "killed:1:1" => { dispatched_at: frozen_at, offset: 0 },
  "alive:2:2" => { dispatched_at: frozen_at, offset: 1 }
}
produce(names["states"], "state", state)

metrics = fixture("consumers_metrics")
metrics[:dispatched_at] = frozen_at
produce(names["metrics"], "metrics", metrics)

app = Rack::MockRequest.new(Karafka::Web::App)
consumers = app.get("/consumers")

assert_equal(200, consumers.status, "GET /consumers response status")

alive_listed = consumers.body.include?("alive:2:2")
killed_hidden = !consumers.body.include?("killed:1:1")

assert(alive_listed, "The process that still reports should be listed")
assert(killed_hidden, "The killed process should not be listed")

status = app.get("/status")
checks = status_checks(status.body)

assert_equal(200, status.status, "GET /status response status")

live_reporting = checks.include?("Live reporting: success")
state_lag = checks.include?("Materializing lag: error")

assert(live_reporting, "The Status page should see live reporting\n#{checks}")
assert(state_lag, "The Status page should report the state lag\n#{checks}")
