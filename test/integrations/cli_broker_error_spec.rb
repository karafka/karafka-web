# frozen_string_literal: true

# Verifies that a Web UI CLI command that fails on a broker error prints a readable message and
# exits with 1 instead of crashing with a Ruby backtrace. The broker rejects the requested
# replication factor of 5 because the scenario cluster has a single broker.
#
# Needs Kafka at `KAFKA_BOOTSTRAP_SERVERS` (default: 127.0.0.1:9092).

require "bundler/setup"
require "open3"
require "securerandom"
require "tmpdir"
require_relative "helper"

include IntegrationHelper

dir = Dir.mktmpdir
boot_file = File.join(dir, "karafka.rb")
# The CLI process loads the boot file, so the random names are fixed here
suffix = SecureRandom.hex(6)

File.write(boot_file, <<~RUBY)
  # frozen_string_literal: true

  require "karafka"
  require "karafka/web"

  class KarafkaApp < Karafka::App
    setup do |config|
      config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
      config.client_id = "it-cli-broker-error-#{suffix}"
    end
  end

  Karafka::Web.setup do |config|
    config.ui.sessions.secret = "#{SecureRandom.hex(64)}"
    config.group_id = "it-cli-broker-error-#{suffix}"
    config.topics.errors.name = "it-cli-broker-error-errors-#{suffix}"
    config.topics.consumers.reports.name = "it-cli-broker-error-reports-#{suffix}"
    config.topics.consumers.states.name = "it-cli-broker-error-states-#{suffix}"
    config.topics.consumers.metrics.name = "it-cli-broker-error-metrics-#{suffix}"
    config.topics.consumers.commands.name = "it-cli-broker-error-commands-#{suffix}"
  end
RUBY

env = { "KARAFKA_BOOT_FILE" => boot_file }

script = <<~RUBY
  require ENV.fetch("KARAFKA_BOOT_FILE")
  ARGV.replace(["migrate", "--replication_factor", "5"])
  Karafka::Web::Cli.start
RUBY

# Kafka may still be starting when this scenario runs in its own container
out = nil
err = nil
status = nil

30.times do
  out, err, status = Open3.capture3(env, "bundle", "exec", "ruby", "-e", script)
  break if out.include?("Invalid replication factor")

  sleep(2)
end

assert_equal(1, status.exitstatus, "migrate should exit with 1 (out: #{out}, err: #{err})")

creation_reported = out.include?("Creating topic")
failure_printed = out.include?("Invalid replication factor")
no_backtrace = !err.include?("Rdkafka::RdkafkaError")

assert(creation_reported, "migrate should report the topic creation it attempts (out: #{out})")
assert(failure_printed, "migrate should print the broker failure (out: #{out})")
assert(no_backtrace, "migrate should not crash with a backtrace (err: #{err})")

puts "CLI broker error: OK"
