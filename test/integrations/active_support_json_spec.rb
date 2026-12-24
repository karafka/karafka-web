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
          consumer(Class.new(Karafka::BaseConsumer) do
            def consume
            end
          end)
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
    _, status = Open3.capture2e(env, "bundle", "install")

    exit(1) unless status.success?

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

    expected_probe = json_requirement.start_with?("~> 3") ? "to_json fails" : "to_json works"

    exit(1) unless probe_out.lines.last.to_s.strip == expected_probe

    setup_script = <<~RUBY
      require ENV.fetch("KARAFKA_BOOT_FILE")
      Karafka::Web::Installer.new.install
      Karafka::Admin.create_topic(TOPIC, 1, 1)
    RUBY

    # Kafka may still be starting when this scenario runs in its own container
    set_up = 30.times.any? do
      _, status = Open3.capture2e(env, "bundle", "exec", "ruby", "-e", setup_script)
      next true if status.success?

      sleep(2)
      false
    end

    exit(1) unless set_up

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
        deserializer = Karafka::Web::Serialization::Deserializer.new
        messages = Karafka::Admin.read_topic(reports, 0, 100)
        puts JSON.generate(messages.map { |message| deserializer.call(message) })
      RUBY
    )

    exit(1) unless status.success?

    running = JSON.parse(reports_out.lines.last, symbolize_names: true)
      .select { |report| report[:process][:status] == "running" }

    exit(1) if running.empty?
    exit(1) unless running.last[:process][:tags].is_a?(Array)

    page_out, status = Open3.capture2e(
      env,
      "bundle", "exec", "ruby", "-e",
      <<~RUBY
        require ENV.fetch("KARAFKA_BOOT_FILE")
        require "rack/mock"
        puts Rack::MockRequest.new(Karafka::Web::App).get("/dashboard").status
      RUBY
    )

    exit(1) unless status.success?
    exit(1) unless page_out.lines.last.to_s.strip == "200"

    # The export normalizer must give the same JSON with ActiveSupport loaded as without it.
    # It is a Pro class and the scenario has no Pro license, so require its file directly.
    _, status = Open3.capture2e(
      env,
      "bundle", "exec", "ruby", "-e",
      <<~RUBY
        require ENV.fetch("KARAFKA_BOOT_FILE")
        require "active_support/time"
        require File.join(Gem.loaded_specs["karafka-web"].full_gem_path, "lib/karafka/web/pro/ui/lib/explorer/exporting/normalizer.rb")
        normalizer = Karafka::Web::Pro::Ui::Lib::Explorer::Exporting::Normalizer
        Time.zone = "Warsaw"
        payload = {
          time: Time.at(0).utc,
          time_with_zone: Time.zone.parse("1970-01-01 00:00:00"),
          date_time: DateTime.new(2009, 2, 13, 23, 31, 30),
          nan: Float::NAN
        }
        expected = '{"time":"1970-01-01T00:00:00.000Z","time_with_zone":"1970-01-01T00:00:00.000+01:00","date_time":"2009-02-13T23:31:30.000+00:00","nan":null}'
        exit(Karafka::Web::Json.generate(normalizer.call(payload)) == expected ? 0 : 1)
      RUBY
    )

    exit(1) unless status.success?
  end
end
