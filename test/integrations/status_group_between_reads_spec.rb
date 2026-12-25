# frozen_string_literal: true

# Verifies that the Status page renders 200 when a second consumer group starts reporting between
# the reports-topic reads of one request. The broken code read the active processes twice for the
# Health data, so a group the second read saw and the first had not raised NoMethodError (500).
# The second group's report is produced from a hook on the reports-topic read, right after the
# first Health read, so the race window is hit on every run.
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
    config.client_id = "it-status-group-between-reads-#{SecureRandom.hex(6)}"
  end
end

names = %w[errors reports states metrics commands].to_h do |name|
  [name, "it-status-group-#{name}-#{suffix}"]
end

Karafka::Web.setup do |config|
  config.group_id = "it-status-group-#{suffix}"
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

def report(process_id, group_id)
  report = fixture("consumers_reports")
  report[:dispatched_at] = Time.now.to_f
  report[:process][:id] = process_id
  consumer_group = report[:consumer_groups].values.first
  consumer_group[:id] = group_id
  report[:consumer_groups] = { group_id => consumer_group }
  report
end

def produce(topic, key, payload)
  Karafka::Web.producer.produce_sync(topic: topic, key: key, payload: payload.to_json)
end

produce(names["reports"], "p:1:1", report("p:1:1", "group_a"))

state = fixture("consumers_states")
state[:dispatched_at] = Time.now.to_f
state[:processes] = { "p:1:1" => { dispatched_at: Time.now.to_f, offset: 0 } }
produce(names["states"], "state", state)

metrics = fixture("consumers_metrics")
metrics[:dispatched_at] = Time.now.to_f
produce(names["metrics"], "metrics", metrics)

second_report = report("p:2:2", "group_b")
reports_topic = names["reports"]
reports_reads = 0

# The Status page reads the reports topic once before the Health data, so the second read of the
# topic is the first one of Health. The second group starts reporting right after it.
admin = Karafka::Web::Ui::Lib::Admin
original_read_topic = admin.method(:read_topic)

admin.define_singleton_method(:read_topic) do |name, *args|
  original_read_topic.call(name, *args).tap do
    next unless name == reports_topic

    reports_reads += 1
    produce(reports_topic, "p:2:2", second_report) if reports_reads == 2
  end
end

response = Rack::MockRequest.new(Karafka::Web::App).get("/status")

assert(
  reports_reads >= 2,
  "The second group must start reporting between the reads (reads: #{reports_reads})"
)
assert_equal(200, response.status, "GET /status response status\n#{status_checks(response.body)}")
