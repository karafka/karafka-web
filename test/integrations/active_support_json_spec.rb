# frozen_string_literal: true

# Verifies that a `karafka server` with the Web UI in an app that loads ActiveSupport's JSON core
# extensions (as Rails does) installs the Web UI, reports and serves its pages, with the json gem
# 2.x and 3.x. With json 3, `#to_json` of ActiveSupport 7.2.0-7.2.3 and 8.0 raises
# `unknown keyword: quirks_mode`.
#
# Needs Kafka at `KAFKA_BOOTSTRAP_SERVERS` (default: 127.0.0.1:9092) and access to rubygems.org.

require "bundler/setup"
require "json"
require "open3"
require "securerandom"
require "tmpdir"
require_relative "helper"

include IntegrationHelper

# How long the server runs, in seconds. Covers a few tracking intervals after it joins the group.
RUN_TIME = 15

[
  ["~> 8.0.0", "~> 2.10"],
  ["~> 8.0.0", "~> 3.0"],
  ["7.2.3", "~> 3.0"]
].each do |active_support_requirement, json_requirement|
  dir = Dir.mktmpdir
  gemfile = File.join(dir, "Gemfile")
  boot_file = File.join(dir, "karafka.rb")
  suffix = SecureRandom.hex(6)

  File.write(gemfile, <<~RUBY)
    source "https://rubygems.org"

    gem "activesupport", "#{active_support_requirement}"
    gem "json", "#{json_requirement}"
    gem "karafka-web", path: "#{File.expand_path("../..", __dir__)}"
  RUBY

  File.write(boot_file, <<~RUBY)
    # frozen_string_literal: true

    require "active_support"
    require "active_support/core_ext/object/json"
    require "karafka"
    require "karafka/web"

    TOPIC = "it-active-support-json-#{suffix}"

    class KarafkaApp < Karafka::App
      setup do |config|
        config.kafka = {
          "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092")
        }
        config.client_id = "it-active-support-json-#{suffix}"
      end

      routes.draw do
        topic TOPIC do
          consumer Class.new(Karafka::BaseConsumer) { def consume = nil }
        end
      end
    end

    Karafka::Web.setup do |config|
      config.ui.sessions.secret = "#{SecureRandom.hex(64)}"
      config.group_id = "it-active-support-json-web-#{suffix}"
      config.topics.errors.name = "it-active-support-json-errors-#{suffix}"
      config.topics.consumers.reports.name = "it-active-support-json-reports-#{suffix}"
      config.topics.consumers.states.name = "it-active-support-json-states-#{suffix}"
      config.topics.consumers.metrics.name = "it-active-support-json-metrics-#{suffix}"
      config.topics.consumers.commands.name = "it-active-support-json-commands-#{suffix}"
    end

    Karafka::Web.enable!
  RUBY

  env = { "BUNDLE_GEMFILE" => gemfile, "KARAFKA_BOOT_FILE" => boot_file }

  Bundler.with_unbundled_env do
    install_out, status = Open3.capture2e(env, "bundle", "install")

    assert(status.success?, "The app bundle should install: #{install_out}")

    probe_out, = Open3.capture2e(
      env,
      "bundle", "exec", "ruby", "-e",
      <<~RUBY
        require ENV.fetch("KARAFKA_BOOT_FILE")

        begin
          { a: 1 }.to_json
          puts "to_json works"
        rescue ArgumentError
          puts "to_json fails"
        end
      RUBY
    )

    assert_equal(
      json_requirement.start_with?("~> 3") ? "to_json fails" : "to_json works",
      probe_out.lines.last.to_s.strip,
      "ActiveSupport #to_json should fail only with json 3"
    )

    setup_script = <<~RUBY
      require ENV.fetch("KARAFKA_BOOT_FILE")
      Karafka::Web::Installer.new.install
      Karafka::Admin.create_topic(TOPIC, 1, 1)
    RUBY

    # Kafka may still be starting when this scenario runs in its own container
    setup_out = nil
    set_up = 30.times.any? do
      setup_out, status = Open3.capture2e(env, "bundle", "exec", "ruby", "-e", setup_script)
      next true if status.success?

      sleep(2)
      false
    end

    assert(set_up, "Web UI install should succeed with json #{json_requirement}: #{setup_out}")

    server_log = File.join(dir, "server.log")
    pid = Process.spawn(env, "bundle", "exec", "karafka", "server", out: server_log, err: server_log)
    sleep(RUN_TIME)
    Process.kill("TERM", pid)
    Process.wait(pid)

    reports_out, status = Open3.capture2e(
      env,
      "bundle", "exec", "ruby", "-e",
      <<~RUBY
        require ENV.fetch("KARAFKA_BOOT_FILE")
        reports = Karafka::Web.config.topics.consumers.reports.name
        deserializer = Karafka::Web::Deserializer.new
        messages = Karafka::Admin.read_topic(reports, 0, 100)
        puts JSON.generate(messages.map { |message| deserializer.call(message) })
      RUBY
    )

    assert(status.success?, "Reading the consumers reports should succeed: #{reports_out}")

    running = JSON.parse(reports_out.lines.last, symbolize_names: true)
      .select { |report| report[:process][:status] == "running" }

    assert(running.any?, "The server should report while running with json #{json_requirement}")

    assert_kind_of(Array, running.last[:process][:tags], "Process tags should be an array")

    page_out, status = Open3.capture2e(
      env,
      "bundle", "exec", "ruby", "-e",
      <<~RUBY
        require ENV.fetch("KARAFKA_BOOT_FILE")
        require "rack/mock"
        puts Rack::MockRequest.new(Karafka::Web::App).get("/dashboard").status
      RUBY
    )

    assert(status.success?, "Requesting the dashboard should succeed: #{page_out}")
    assert_equal("200", page_out.lines.last.to_s.strip, "The dashboard should render")
  end
end
