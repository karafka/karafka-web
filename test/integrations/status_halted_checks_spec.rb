# frozen_string_literal: true

# Verifies that on the Status page of a fresh setup (Web UI topics not created yet) every check
# halted by the failed topics check shows the "Halted" label and names the topics check.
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

class KarafkaApp < Karafka::App
  setup do |config|
    config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
    config.client_id = "it-status-halted-#{SecureRandom.hex(6)}"
  end
end

Karafka::Web.setup do |config|
  config.group_id = "it-status-halted-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.topics.errors.name = "it-status-halted-errors-#{suffix}"
  config.topics.consumers.reports.name = "it-status-halted-reports-#{suffix}"
  config.topics.consumers.states.name = "it-status-halted-states-#{suffix}"
  config.topics.consumers.metrics.name = "it-status-halted-metrics-#{suffix}"
  config.topics.consumers.commands.name = "it-status-halted-commands-#{suffix}"
end

Karafka::Web.enable!

response = Rack::MockRequest.new(Karafka::Web::App).get("/status")

assert_equal(200, response.status, "GET /status response status\n#{response.body[0, 2_000]}")

body = response.body
reason = "Not checked: <strong>Web UI topics presence</strong> must pass first."

# Each check on the page with its alert type (secondary when halted, success for a passed check
# shown as a plain alert), so a failure shows which checks were not halted and how they ended
checks = body.scan(%r{class="alert(?:-box)? alert(?:-box)?-(\w+)".*?<span>\s*(.*?)\s*</span>}m)
  .map { |type, title| "#{title}: #{type}" }
  .join("\n")

assert_equal(12, body.scan(reason).size, "Checks halted by the topics check\n#{checks}")
assert_equal(12, body.scan(">Halted</span>").size, "Checks with the Halted label\n#{checks}")

migrate_named = body.include?("bundle exec karafka-web migrate")

assert(migrate_named, "The topics failure should name the migrate command")
