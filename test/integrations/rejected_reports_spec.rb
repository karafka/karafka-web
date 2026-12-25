# frozen_string_literal: true

# Verifies the end-to-end path of a malformed consumers report: a real server rejects it at
# ingest, keeps it out of the process pages, flags it on the Status page and, after a restart
# that replays the uncommitted reports, stores the rejection only once.
#
# Needs Kafka at `KAFKA_BOOTSTRAP_SERVERS` (default: 127.0.0.1:9092).

require "bundler/setup"
require "json"
require "rack/mock"
require "securerandom"
require "tmpdir"
require "timeout"
require_relative "helper"

include IntegrationHelper

dir = Dir.mktmpdir
boot_file = File.join(dir, "karafka.rb")
suffix = SecureRandom.hex(6)
malformed_id = "malformed:#{suffix}"

File.write(boot_file, <<~RUBY)
  # frozen_string_literal: true

  require "karafka"
  require "karafka/web"

  TOPIC = "it-rejected-reports-#{suffix}"

  class KarafkaApp < Karafka::App
    setup do |config|
      config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
      config.client_id = "it-rejected-reports-#{suffix}"
      config.shutdown_timeout = 20_000
    end

    routes.draw do
      topic TOPIC do
        consumer Class.new(Karafka::BaseConsumer) { def consume; end }
      end
    end
  end

  Karafka::Web.setup do |config|
    config.ui.sessions.secret = "#{SecureRandom.hex(64)}"
    config.group_id = "it-rejected-reports-web-#{suffix}"
    config.topics.errors.name = "it-rejected-reports-errors-#{suffix}"
    config.topics.consumers.reports.name = "it-rejected-reports-reports-#{suffix}"
    config.topics.consumers.states.name = "it-rejected-reports-states-#{suffix}"
    config.topics.consumers.metrics.name = "it-rejected-reports-metrics-#{suffix}"
    config.topics.consumers.commands.name = "it-rejected-reports-commands-#{suffix}"
    config.tracking.interval = 30_000
    # Only the first flush after the warm-up marks the reports as consumed within this
    # scenario; it stays below twice the tracking interval so the materializing lag check
    # the validity check depends on does not fail
    config.processing.interval = 55_000
    # Keep the rejection visible for the whole scenario
    config.ttl = 300_000
  end

  Karafka::Web.enable!
RUBY

ENV["KARAFKA_BOOT_FILE"] = boot_file
require boot_file

# Kafka may still be starting when this scenario runs in its own container
installed = 30.times.any? do
  Karafka::Web::Installer.new.install
  true
rescue Rdkafka::RdkafkaError, Rdkafka::AbstractHandle::WaitTimeoutError
  sleep(2)
  false
end

assert(installed, "Web UI install should succeed")

reports_topic = Karafka::Web.config.topics.consumers.reports.name
log = File.join(dir, "server.log")

start_server = -> { Process.spawn("bundle", "exec", "karafka", "server", out: log, err: log) }

stop_server = lambda do |pid|
  Process.kill("TERM", pid)
  Process.wait(pid)
end

current_state = -> { Karafka::Web::States::ConsumersState.current! }

wait_for = lambda do |description, &condition|
  Timeout.timeout(120) { sleep(0.5) until condition.call }
rescue Timeout::Error
  puts File.read(log)

  assert(false, "Timed out waiting for #{description}")
end

committed_offset = lambda do
  Karafka::Admin
    .read_lags_with_offsets({ Karafka::Web.config.group_id => [reports_topic] })
    .dig(Karafka::Web.config.group_id, reports_topic, 0, :offset)
end

first_pid = start_server.call

wait_for.call("the first state flush") { !current_state.call[:processes].empty? }

# Give the app consumer real work so its reports carry its subscription state
5.times { |i| Karafka.producer.produce_sync(topic: TOPIC, payload: i.to_s) }
sleep(5)

# A current-schema report that fails the ingest contract: it carries only the process identity.
# It arrives after the first flush, so it is not marked as consumed before the restart
malformed = {
  schema_version: Karafka::Web::Schemas::CONSUMERS_REPORTS_VERSION,
  type: "consumer",
  dispatched_at: Time.now.to_f,
  process: { id: malformed_id }
}

malformed_offset = Karafka.producer
  .produce_sync(topic: reports_topic, payload: malformed.to_json, key: malformed_id)
  .offset

# Give the Web UI consumer time to reject it
sleep(5)

stop_server.call(first_pid)

rejections = current_state.call[:rejected_reports]

assert_equal(1, rejections.to_a.size, "One rejection after the first server")
assert_equal(malformed_id, rejections.first[:process_id], "Rejection process id")
assert_equal(malformed_offset, rejections.first[:offset], "Rejection offset")
has_errors = rejections.first[:errors].any?

assert(has_errors, "Rejection contract errors")

second_pid = start_server.call

# The restarted server replays the reports of the uncommitted window and marks them consumed
wait_for.call("the replayed reports marked as consumed") { committed_offset.call >= malformed_offset }

rejections = current_state.call[:rejected_reports]

assert_equal(1, rejections.to_a.size, "The replay must not store the rejection again")
assert_equal(malformed_offset, rejections.first[:offset], "Rejection offset after the replay")

# The UI runs while the second server still reports, so the checks the validity one depends on
# are not halted by an aged state. The state calculation check needs an active process whose
# reports carry a subscription to the reports topic
wait_for.call("an active subscription to the reports topic") do
  Karafka::Web::Ui::Models::Health
    .current(Karafka::Web::Ui::Models::ConsumersState.current!)
    .values
    .flat_map { |consumer_group| consumer_group[:topics].keys }
    .include?(reports_topic)
end
status = Rack::MockRequest.new(Karafka::Web::App).get("/status")

assert_equal(200, status.status, "GET /status response status")
names_rejection = status.body.include?(malformed_id)

assert(
  names_rejection,
  "The Status page names the rejected process\n#{status_checks(status.body)}"
)

checks = status_checks(status.body)
warns = checks.include?("Consumers reports validity: warning")

assert(warns, "The reports validity check warns\n#{checks}")

consumers = Rack::MockRequest.new(Karafka::Web::App).get("/consumers")

assert_equal(200, consumers.status, "GET /consumers response status")
hidden = !consumers.body.include?(malformed_id)

assert(hidden, "The rejected process is not on /consumers")

live_id = current_state.call[:processes].keys.reject { |id| id.to_s == malformed_id }.first

assert(live_id, "A healthy process should be registered in the state")
shows_live = consumers.body.include?(live_id.to_s)

assert(shows_live, "The healthy process is on /consumers")

stop_server.call(second_pid)

puts "Rejected reports end to end: OK"
