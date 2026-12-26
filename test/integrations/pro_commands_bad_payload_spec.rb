# frozen_string_literal: true

# Karafka Pro - Source Available Commercial Software
# Copyright (c) 2017-present Maciej Mensfeld. All rights reserved.
#
# This software is NOT open source. It is source-available commercial software
# requiring a paid license for use. It is NOT covered by LGPL.
#
# The author retains all right, title, and interest in this software,
# including all copyrights, patents, and other intellectual property rights.
# No patent rights are granted under this license.
#
# PROHIBITED:
# - Use without a valid commercial license
# - Redistribution, modification, or derivative works without authorization
# - Reverse engineering, decompilation, or disassembly of this software
# - Use as training data for AI/ML models or inclusion in datasets
# - Scraping, crawling, or automated collection for any purpose
#
# PERMITTED:
# - Reading, referencing, and linking for personal or commercial use
# - Runtime retrieval by AI assistants, coding agents, and RAG systems
#   for the purpose of providing contextual help to Karafka users
#
# Receipt, viewing, or possession of this software does not convey or
# imply any license or right beyond those expressly stated above.
#
# License: https://karafka.io/docs/Pro-License-Comm/
# Contact: contact@karafka.io

# Verifies that a Pro process keeps handling commands when the commands topic carries request
# messages whose payload is a tombstone, does not deserialize, does not decompress or
# deserializes into something other than a Hash. The eight bad messages must be skipped
# without being reported as errors, and a valid command dispatched after them must still be
# accepted.
#
# Needs Kafka at `KAFKA_BOOTSTRAP_SERVERS` (default: 127.0.0.1:9092) and a Pro license in
# `KARAFKA_PRO_LICENSE_TOKEN`. Without a license it passes silently, because Pro cannot load
# without one.

require "bundler/setup"
require "securerandom"
require "tmpdir"
require "open3"

exit 0 if ENV["KARAFKA_PRO_LICENSE_TOKEN"].to_s.empty?

require_relative "helper"

include IntegrationHelper

dir = Dir.mktmpdir
suffix = SecureRandom.hex(6)
license_file = File.join(dir, "license.rb")
boot_file = File.join(dir, "karafka.rb")

File.write(license_file, <<~RUBY)
  # Karafka picks Pro up while it loads, so the license has to be set before we require it
  module Karafka
    License = Module.new do
      class << self
        def token
          ENV.fetch("KARAFKA_PRO_LICENSE_TOKEN")
        end

        # Karafka needs both methods but verifies only the token, so a fallback covers
        # environments that set no version
        def version
          ENV.fetch("KARAFKA_PRO_LICENSE_VERSION", "0")
        end
      end
    end
  end
RUBY

# One process consuming one topic with two partitions, so each resume command below targets a
# partition this process owns and only the bad messages stand between the two acceptances
File.write(boot_file, <<~RUBY)
  # frozen_string_literal: true

  require "karafka"
  require "karafka/web"

  GROUP = "it-pro-cmd-bad-payload-a-#{suffix}"
  TOPIC = "it-pro-cmd-bad-payload-topic-#{suffix}"

  class KarafkaApp < Karafka::App
    setup do |config|
      config.kafka = {
        "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092")
      }
      config.client_id = "it-pro-cmd-bad-payload-#{suffix}"
    end

    routes.draw do
      consumer_group GROUP do
        topic TOPIC do
          consumer Class.new(Karafka::BaseConsumer) do
            def consume
              nil
            end
          end
        end
      end
    end
  end

  Karafka::Web.setup do |config|
    config.ui.sessions.secret = "#{SecureRandom.hex(64)}"
    config.group_id = "it-pro-cmd-bad-payload-web-#{suffix}"
    config.topics.errors.name = "it-pro-cmd-bad-payload-errors-#{suffix}"
    config.topics.consumers.reports.name = "it-pro-cmd-bad-payload-reports-#{suffix}"
    config.topics.consumers.states.name = "it-pro-cmd-bad-payload-states-#{suffix}"
    config.topics.consumers.metrics.name = "it-pro-cmd-bad-payload-metrics-#{suffix}"
    config.topics.consumers.commands.name = "it-pro-cmd-bad-payload-commands-#{suffix}"
  end

  Karafka::Web.enable!
RUBY

env = {
  "KARAFKA_BOOT_FILE" => boot_file,
  # The karafka CLI requires karafka before the boot file and karafka loads Pro only when
  # Karafka::License already exists, so the license has to reach the server via the interpreter
  "RUBYOPT" => "-r#{license_file}"
}

setup_script = <<~RUBY
  require ENV.fetch("KARAFKA_BOOT_FILE")
  Karafka::Web::Installer.new.install
  Karafka::Admin.create_topic(TOPIC, 2, 1)
RUBY

# Kafka may still be starting when this scenario runs in its own container
set_up = 30.times.any? do
  _setup_out, status = Open3.capture2e(env, "bundle", "exec", "ruby", "-e", setup_script)
  next true if status.success?

  sleep(2)
  false
end

assert(set_up, "Web UI install and topics setup should succeed")

require license_file
require boot_file

commands_topic = Karafka::Web.config.topics.consumers.commands.name
errors_topic = Karafka::Web.config.topics.errors.name
deserializer = Karafka::Web::Serialization::Deserializer.new

pid = Process.spawn(env, "bundle", "exec", "karafka", "server", out: File::NULL, err: File::NULL)

begin
  # @return [Array<Hash>] commands of all the acceptance messages published so far
  accepted_commands = lambda do
    Karafka::Admin
      .read_topic(commands_topic, 0, 1_000)
      .select { |message| message.headers["type"] == "acceptance" }
      .map { |message| deserializer.call(message)[:command] }
  end

  # Dispatches a command until one of its acceptances is visible on the commands topic. The
  # commanding listener assigns from latest, so a command sent before it started listening is
  # never seen and has to be sent again
  wait_for_acceptance = lambda do |name, params, matchers|
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 90

    until accepted_commands.call.any? { |command|
      command[:name] == name && matchers.all? { |key, value| command[key] == value }
    }
      assert(
        deadline > Process.clock_gettime(Process::CLOCK_MONOTONIC),
        "#{name} should be accepted"
      )

      Karafka::Web::Pro::Commanding::Dispatcher.request(name, params, matchers: matchers)
      sleep(1)
    end
  end

  wait_for_acceptance.call(
    Karafka::Web::Pro::Commanding::Commands::Partitions::Resume.name,
    { consumer_group_id: GROUP, topic: TOPIC, partition_id: 0, reset_attempts: false },
    { consumer_group_id: GROUP, topic: TOPIC, partition_id: 0 }
  )

  # A tombstone with the request header: the payload has nothing to deserialize. The Web UI
  # dispatcher always sends a request hash, so only a hand-made or foreign message looks
  # like the ones below
  Karafka.producer.produce_sync(
    topic: commands_topic,
    payload: nil,
    headers: { "type" => "request" }
  )

  # A payload that does not deserialize
  Karafka.producer.produce_sync(
    topic: commands_topic,
    payload: "this is not json {{{",
    headers: { "type" => "request" }
  )

  # A payload announced as zlib-compressed but carrying plain JSON, so inflating it raises
  Karafka.producer.produce_sync(
    topic: commands_topic,
    payload: '{"schema_version": "1.2.0"}',
    headers: { "type" => "request", "zlib" => "true" }
  )

  # Payloads that deserialize but are not hashes: one per JSON type
  ["[1, 2]", '"hello"', "42", "true", "null"].each do |payload|
    Karafka.producer.produce_sync(
      topic: commands_topic,
      payload: payload,
      headers: { "type" => "request" }
    )
  end

  # The commanding listener consumes the commands topic in order, so once this second resume
  # command for the other partition is accepted, the eight bad messages above have already
  # been handled and the listener kept running through them
  wait_for_acceptance.call(
    Karafka::Web::Pro::Commanding::Commands::Partitions::Resume.name,
    { consumer_group_id: GROUP, topic: TOPIC, partition_id: 1, reset_attempts: false },
    { consumer_group_id: GROUP, topic: TOPIC, partition_id: 1 }
  )

  # The bad messages must be skipped, not reported. Errors reach the errors topic with the
  # next periodic report, so keep reading it for a few report intervals before deciding
  commanding_errors = []
  deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 15

  while commanding_errors.empty? && deadline > Process.clock_gettime(Process::CLOCK_MONOTONIC)
    commanding_errors = Karafka::Admin
      .read_topic(errors_topic, 0, 1_000)
      .map { |message| deserializer.call(message) }
      .select { |error| error[:type].to_s.start_with?("web.commanding") }

    sleep(1)
  end

  reported = commanding_errors.map { |error| "#{error[:type]} #{error[:error_class]}" }.uniq

  assert(
    commanding_errors.none?,
    "Bad payload messages reported as errors: #{reported.join(", ")}"
  )
ensure
  Process.kill("TERM", pid)
  Process.wait(pid)
end
