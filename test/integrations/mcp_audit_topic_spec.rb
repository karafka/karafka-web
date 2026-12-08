# frozen_string_literal: true

# Verifies that the Web UI install without Pro creates the Web UI topics but not the MCP audit
# topic, as its settings exist only in Pro.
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
suffix = SecureRandom.hex(6)

File.write(boot_file, <<~RUBY)
  # frozen_string_literal: true

  require "karafka"
  require "karafka/web"

  class KarafkaApp < Karafka::App
    setup do |config|
      config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
      config.client_id = "it-mcp-audit-#{suffix}"
    end
  end

  Karafka::Web.setup do |config|
    config.ui.sessions.secret = "#{SecureRandom.hex(64)}"
    config.group_id = "it-mcp-audit-web-#{suffix}"
    config.topics.errors.name = "it-mcp-audit-errors-#{suffix}"
    config.topics.consumers.reports.name = "it-mcp-audit-reports-#{suffix}"
    config.topics.consumers.states.name = "it-mcp-audit-states-#{suffix}"
    config.topics.consumers.metrics.name = "it-mcp-audit-metrics-#{suffix}"
    config.topics.consumers.commands.name = "it-mcp-audit-commands-#{suffix}"
  end
RUBY

env = { "KARAFKA_BOOT_FILE" => boot_file }

# Kafka may still be starting when this scenario runs
install_out = nil
installed = 30.times.any? do
  install_out, status = Open3.capture2e(
    env,
    "bundle", "exec", "ruby", "-e",
    'require ENV.fetch("KARAFKA_BOOT_FILE"); Karafka::Web::Installer.new.install'
  )
  next true if status.success?

  sleep(2)
  false
end

puts install_out unless installed

assert(installed, "Web UI install should succeed")
assert_includes(install_out, "it-mcp-audit-errors-#{suffix}", "Install should create the Web UI topics")
refute_includes(install_out, "mcp_audit", "Install without Pro should not create the MCP audit topic")

puts "MCP audit topic integration test passed"
