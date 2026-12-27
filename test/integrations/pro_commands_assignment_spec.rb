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

# Verifies that a Pro process accepts partition and topic commands only when one single
# assignment of its own matches all the criteria of the command at once. A partition command
# for a partition the process does not own in the command's consumer group and a topic command
# for a topic the process does not consume in that group must get no acceptance, even when
# other assignments match each criterion on its own.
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

# One process consuming two topics in one consumer group and one topic in another one, so each
# criterion of the wrong commands below matches some assignment on its own but no single
# assignment matches all of them together
File.write(boot_file, <<~RUBY)
  # frozen_string_literal: true

  require "karafka"
  require "karafka/web"

  GROUP_A = "it-pro-cmd-match-a-#{suffix}"
  GROUP_B = "it-pro-cmd-match-b-#{suffix}"
  TOPIC_A = "it-pro-cmd-match-topic-a-#{suffix}"
  TOPIC_B = "it-pro-cmd-match-topic-b-#{suffix}"
  TOPIC_C = "it-pro-cmd-match-topic-c-#{suffix}"

  class KarafkaApp < Karafka::App
    setup do |config|
      config.kafka = {
        "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092")
      }
      config.client_id = "it-pro-cmd-match-#{suffix}"
    end

    routes.draw do
      consumer_group GROUP_A do
        topic TOPIC_A do
          consumer Class.new(Karafka::BaseConsumer) { def consume = nil }
        end

        topic TOPIC_B do
          consumer Class.new(Karafka::BaseConsumer) { def consume = nil }
        end
      end

      consumer_group GROUP_B do
        topic TOPIC_C do
          consumer Class.new(Karafka::BaseConsumer) { def consume = nil }
        end
      end
    end
  end

  Karafka::Web.setup do |config|
    config.ui.sessions.secret = "#{SecureRandom.hex(64)}"
    config.group_id = "it-pro-cmd-match-web-#{suffix}"
    config.topics.errors.name = "it-pro-cmd-match-errors-#{suffix}"
    config.topics.consumers.reports.name = "it-pro-cmd-match-reports-#{suffix}"
    config.topics.consumers.states.name = "it-pro-cmd-match-states-#{suffix}"
    config.topics.consumers.metrics.name = "it-pro-cmd-match-metrics-#{suffix}"
    config.topics.consumers.commands.name = "it-pro-cmd-match-commands-#{suffix}"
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
  Karafka::Admin.create_topic(TOPIC_A, 1, 1)
  Karafka::Admin.create_topic(TOPIC_B, 2, 1)
  Karafka::Admin.create_topic(TOPIC_C, 1, 1)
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

  # Both groups have to be assigned before the wrong commands say anything: the partition case
  # needs TOPIC_B/1 in GROUP_A and the topic case needs TOPIC_C in GROUP_B
  wait_for_acceptance.call(
    Karafka::Web::Pro::Commanding::Commands::Partitions::Resume.name,
    {
      consumer_group_id: GROUP_A,
      topic: TOPIC_B,
      partition_id: 1,
      reset_attempts: false
    },
    { consumer_group_id: GROUP_A, topic: TOPIC_B, partition_id: 1 }
  )

  wait_for_acceptance.call(
    Karafka::Web::Pro::Commanding::Commands::Topics::Resume.name,
    { consumer_group_id: GROUP_B, topic: TOPIC_C, reset_attempts: false },
    { consumer_group_id: GROUP_B, topic: TOPIC_C }
  )

  # TOPIC_A is assigned in GROUP_A but only with partition 0 and TOPIC_C is assigned only in
  # GROUP_B, so no assignment of this process matches either of these commands
  Karafka::Web::Pro::Commanding::Dispatcher.request(
    Karafka::Web::Pro::Commanding::Commands::Partitions::Pause.name,
    {
      consumer_group_id: GROUP_A,
      topic: TOPIC_A,
      partition_id: 1,
      duration: 0,
      prevent_override: false
    },
    matchers: { consumer_group_id: GROUP_A, topic: TOPIC_A, partition_id: 1 }
  )

  Karafka::Web::Pro::Commanding::Dispatcher.request(
    Karafka::Web::Pro::Commanding::Commands::Topics::Pause.name,
    {
      consumer_group_id: GROUP_A,
      topic: TOPIC_C,
      duration: 0,
      prevent_override: false
    },
    matchers: { consumer_group_id: GROUP_A, topic: TOPIC_C }
  )

  # The commanding listener consumes the commands topic in order, so once this valid command
  # is accepted, the two wrong ones above have already been matched
  wait_for_acceptance.call(
    Karafka::Web::Pro::Commanding::Commands::Partitions::Resume.name,
    {
      consumer_group_id: GROUP_A,
      topic: TOPIC_B,
      partition_id: 0,
      reset_attempts: false
    },
    { consumer_group_id: GROUP_A, topic: TOPIC_B, partition_id: 0 }
  )

  names = accepted_commands.call.map { |command| command[:name] }

  assert(
    names.none?("partitions.pause"),
    "A partition command for a partition this process does not own should not be accepted"
  )

  assert(
    names.none?("topics.pause"),
    "A topic command for a topic this process does not consume in its group should not be " \
    "accepted"
  )
ensure
  Process.kill("TERM", pid)
  Process.wait(pid)
end
