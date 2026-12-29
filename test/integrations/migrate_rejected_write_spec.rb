# frozen_string_literal: true

# Verifies that `karafka-web migrate` waits for the broker to acknowledge the states it writes.
#
# A write the broker rejects must stop the command with exit code 1 and leave the data at the old
# schema, instead of printing that the migration completed and exiting 0. A successful run still
# exits 0 and migrates the data, and a rerun after a rejected write finishes the migration. A
# producer of the user's own set to `acks: 0` does not bring the lost write back.
#
# We reject the metrics write with a topic-level `max.message.bytes` below the size of the
# migrated record batch. The broker rejects that write, and only a producer that waits for the
# acknowledgement sees the failure: a fire-and-forget one drops it.
#
# Needs Kafka at `KAFKA_BOOTSTRAP_SERVERS` (default: 127.0.0.1:9092).

require "bundler/setup"
require "json"
require "securerandom"
require "tmpdir"
require "zlib"
require_relative "helper"

include IntegrationHelper

# Cap below the migrated metrics record batch but above the initial 0.0.0 one, so the broker
# accepts the initial state and rejects the migrated one. `max.message.bytes` bounds the whole
# record batch (key, headers and batch overhead included), not the payload on its own.
METRICS_CAP = 160

dir = Dir.mktmpdir
boot_file = File.join(dir, "karafka.rb")
runner = File.join(dir, "run_migrate.rb")

# The subprocess loads this through the CLI, exactly like `bin/karafka-web migrate` does.
File.write(
  runner,
  <<~RUBY
    # frozen_string_literal: true

    ENV["KARAFKA_CLI"] = "true"
    ARGV.replace(["migrate"])

    require "karafka"
    require "karafka/web"

    Karafka::Cli::Base.load
    Karafka::Web::Cli.start
  RUBY
)

# Boot file shared by both runs. Topic names come from IT_SUFFIX so each run uses its own topics.
File.write(
  boot_file,
  <<~'RUBY'
    # frozen_string_literal: true

    require "karafka"
    require "karafka/web"
    require "securerandom"

    SUFFIX = ENV.fetch("IT_SUFFIX")

    class KarafkaApp < Karafka::App
      setup do |config|
        config.kafka = {
          "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092")
        }
        config.client_id = "it-migrate-#{SUFFIX}"
      end

      routes.draw do
        # no business routes: migrate does not consume
      end
    end

    Karafka::Web.setup do |config|
      config.ui.sessions.secret = SecureRandom.hex(64)
      config.group_id = "it-migrate-web-#{SUFFIX}"
      config.topics.errors.name = "it-migrate-#{SUFFIX}-errors"
      config.topics.consumers.reports.name = "it-migrate-#{SUFFIX}-reports"
      config.topics.consumers.states.name = "it-migrate-#{SUFFIX}-states"
      config.topics.consumers.metrics.name = "it-migrate-#{SUFFIX}-metrics"
      config.topics.consumers.commands.name = "it-migrate-#{SUFFIX}-commands"

      # A producer of the user's own, set to fire and forget: the migration must still wait
      if ENV["IT_CUSTOM_PRODUCER"]
        config.producer = WaterDrop::Producer.new do |producer_config|
          producer_config.kafka = {
            "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092"),
            "acks": 0
          }
        end
      end
    end

    Karafka::Web.enable!
  RUBY
)

require "karafka"
require "karafka/web"

class ParentApp < Karafka::App
  setup do |config|
    config.kafka = {
      "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092")
    }
    config.client_id = "it-migrate-parent-#{SecureRandom.hex(6)}"
  end

  routes.draw do
    # no routes: the parent only reads and creates topics through the admin API
  end
end

# Kafka may still be starting when this scenario runs in its own container
ready = 30.times.any? do
  Karafka::Admin.create_topic("it-migrate-probe", 1, 1)
  true
rescue Rdkafka::RdkafkaError => e
  next true if e.code == :topic_already_exists

  sleep(2)
  false
end

assert(ready, "Kafka should be reachable")

# Runs `karafka-web migrate` in a subprocess and returns its exit status plus the paths of its
# stdout and stderr. The two streams go to separate files: one file opened twice lets the two
# writers overwrite each other.
run_migrate = lambda do |suffix, custom: false|
  out = File.join(dir, "migrate-#{suffix}.out")
  err = File.join(dir, "migrate-#{suffix}.err")
  env = { "IT_SUFFIX" => suffix, "KARAFKA_BOOT_FILE" => boot_file }
  env["IT_CUSTOM_PRODUCER"] = "1" if custom

  pid = Process.spawn(
    env,
    "bundle", "exec", "ruby", runner,
    out: out, err: err
  )
  Process.wait(pid)
  [$?, out, err]
end

# Reads the schema_version of the last record of a topic, inflating the migrated payload or parsing
# the raw initial one.
schema_of = lambda do |topic|
  message = Karafka::Admin.read_topic(topic, 0, 5).last
  return nil unless message

  raw = message.raw_payload
  json = begin
    Zlib::Inflate.inflate(raw)
  rescue Zlib::Error
    raw
  end

  JSON.parse(json, symbolize_names: true)[:schema_version]
end

states_version = Karafka::Web::Schemas::CONSUMERS_STATES_VERSION
metrics_version = Karafka::Web::Schemas::CONSUMERS_METRICS_VERSION

# Success: a normal migrate migrates the states and exits 0.
ok_suffix = SecureRandom.hex(6)
status, out = run_migrate.call(ok_suffix)

assert_equal(0, status.exitstatus, "a successful migrate should exit 0 (see #{out})")
assert_equal(
  states_version,
  schema_of.call("it-migrate-#{ok_suffix}-states"),
  "a successful migrate should migrate the consumers states"
)
assert_equal(
  metrics_version,
  schema_of.call("it-migrate-#{ok_suffix}-metrics"),
  "a successful migrate should migrate the metrics state"
)

# Failure: with the metrics topic rejecting the migrated write, migrate stops with exit 1 and the
# metrics state stays at the old schema.
#
# We seed the 0.0.0 states from this process so the subprocess's CreateInitialStates skips its own
# write. That keeps the migration write the first produce to the metrics topic in the subprocess,
# so it is the broker that rejects it (not a locally cached size limit) and only a producer that
# waits for the acknowledgement sees the failure.
fail_suffix = SecureRandom.hex(6)
fail_states_topic = "it-migrate-#{fail_suffix}-states"
fail_metrics_topic = "it-migrate-#{fail_suffix}-metrics"
Karafka::Admin.create_topic(fail_states_topic, 1, 1)
Karafka::Admin.create_topic(fail_metrics_topic, 1, 1, { "max.message.bytes": METRICS_CAP })
# Give the broker a moment to propagate the new topics before we write and the subprocess reads them
sleep(3)

initial = '{"schema_version":"0.0.0"}'
Karafka.producer.produce_sync(topic: fail_states_topic, key: fail_states_topic, payload: initial)
Karafka.producer.produce_sync(topic: fail_metrics_topic, key: fail_metrics_topic, payload: initial)

status, out, err = run_migrate.call(fail_suffix)
# Read the logs before the rerun below, which overwrites them
rejected_out = File.read(out)
rejected_err = File.read(err)

assert_equal(1, status.exitstatus, "a rejected write should stop migrate with exit 1 (see #{err})")
assert(
  rejected_err.include?("WaterDrop::Errors::ProduceManyError"),
  "a rejected write should report the produce error (see #{err})"
)
assert(
  rejected_err.include?("\tfrom "),
  "a rejected write should print the error with its backtrace (see #{err})"
)
assert(
  !rejected_out.include?("completed") && !rejected_err.include?("completed"),
  "a rejected write should not report completion (see #{out})"
)
assert_equal(
  "0.0.0",
  schema_of.call(fail_metrics_topic),
  "a rejected write should leave the metrics state at the old schema"
)

# Rerun: once the broker accepts the write again, a rerun migrates the data the failed run left
# behind and exits 0.
resource = Karafka::Admin::Configs::Resource.new(type: :topic, name: fail_metrics_topic)
resource.set("max.message.bytes", "1000000")
Karafka::Admin::Configs.alter(resource)
# Give the broker a moment to propagate the new limit before the subprocess writes again
sleep(3)

status, out = run_migrate.call(fail_suffix)

assert_equal(0, status.exitstatus, "a rerun after a rejected write should exit 0 (see #{out})")
assert_equal(
  metrics_version,
  schema_of.call(fail_metrics_topic),
  "a rerun after a rejected write should migrate the metrics state"
)

# Custom producer set to `acks: 0`: the migration still waits for the broker, so the rejected
# write stops the command instead of being dropped by the user's own producer settings.
custom_suffix = SecureRandom.hex(6)
custom_states = "it-migrate-#{custom_suffix}-states"
custom_metrics = "it-migrate-#{custom_suffix}-metrics"
Karafka::Admin.create_topic(custom_states, 1, 1)
Karafka::Admin.create_topic(custom_metrics, 1, 1, { "max.message.bytes": METRICS_CAP })
sleep(3)
Karafka.producer.produce_sync(topic: custom_states, key: custom_states, payload: initial)
Karafka.producer.produce_sync(topic: custom_metrics, key: custom_metrics, payload: initial)

status, _, err = run_migrate.call(custom_suffix, custom: true)

assert_equal(
  1,
  status.exitstatus,
  "a rejected write with a custom acks: 0 producer should stop migrate with exit 1 (see #{err})"
)
assert_equal(
  "0.0.0",
  schema_of.call(custom_metrics),
  "a custom acks: 0 producer should not drop the migrated metrics write"
)

puts "Migrate rejected write: OK"
