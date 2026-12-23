# frozen_string_literal: true

# Verifies the Pro runtime settings end to end: the migrate creates the settings topic, a save on
# the Settings page narrows the MCP changing tools listed over MCP, a page save cannot enable a
# tool the boot config does not enable, and a tool the boot config gains after a save is on and
# can be turned off.
#
# Needs Kafka at `KAFKA_BOOTSTRAP_SERVERS` (default: 127.0.0.1:9092) and a Pro license in
# `KARAFKA_PRO_LICENSE_TOKEN`. Without a license it passes unrun, because Pro cannot load without
# one.

require "bundler/setup"
require "securerandom"
require "rack/mock"

exit 0 if ENV["KARAFKA_PRO_LICENSE_TOKEN"].to_s.empty?

# Karafka picks Pro up while it loads, so the license has to be set before we require it
module Karafka
  License = Module.new do
    class << self
      def token
        ENV.fetch("KARAFKA_PRO_LICENSE_TOKEN")
      end

      # Karafka needs both methods but verifies only the token, so a fallback covers environments
      # that set no version
      def version
        ENV.fetch("KARAFKA_PRO_LICENSE_VERSION", "0")
      end
    end
  end
end

require "karafka"
require "karafka/web"
require_relative "helper"

include IntegrationHelper

suffix = SecureRandom.hex(6)
settings_topic = "it-pro-settings-#{suffix}"

class KarafkaApp < Karafka::App
  setup do |config|
    config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
    config.client_id = "it-pro-settings-#{SecureRandom.hex(6)}"
  end
end

Karafka::Web.setup do |config|
  config.group_id = "it-pro-settings-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.topics.errors.name = "it-pro-settings-errors-#{suffix}"
  config.topics.consumers.reports.name = "it-pro-settings-reports-#{suffix}"
  config.topics.consumers.states.name = "it-pro-settings-states-#{suffix}"
  config.topics.consumers.metrics.name = "it-pro-settings-metrics-#{suffix}"
  config.topics.consumers.commands.name = "it-pro-settings-commands-#{suffix}"
  config.topics.trails.name = "it-pro-settings-trails-#{suffix}"
  config.topics.settings.name = settings_topic
  config.ui.settings.active = true
  config.mcp.changing_tools = %w[karafka_pause_topic karafka_delete_topic]
end

$stdout = StringIO.new
Karafka::Web::Installer.new.migrate
$stdout = STDOUT

tools = lambda do
  response = Rack::MockRequest.new(Karafka::Web::Mcp::App).post(
    "/",
    "CONTENT_TYPE" => "application/json",
    "rack.input" => StringIO.new({ jsonrpc: "2.0", id: 1, method: "tools/list" }.to_json)
  )

  JSON.parse(response.body).dig("result", "tools").map { |tool| tool["name"] }
end

ui = Rack::MockRequest.new(Karafka::Web::Pro::Ui::App)
# Browsers send it, and the Web UI refuses POSTs without a same-origin one
same_origin = { "HTTP_SEC_FETCH_SITE" => "same-origin" }

created = Karafka::Admin.cluster_info.topics.any? { |topic| topic[:topic_name] == settings_topic }

assert(created, "Migrate did not create the settings topic")

boot_listed = tools.call.include?("karafka_delete_topic")

assert(boot_listed, "Boot tool not listed before a save")

response = ui.post(
  "/settings",
  same_origin.merge(
    params: {
      version: "0",
      changing_tools: { "karafka_pause_topic" => "on", "karafka_delete_topic" => "off" }
    }
  )
)

assert_equal(302, response.status, "Narrowing save status")

listed = tools.call
kept_listed = listed.include?("karafka_pause_topic")
disabled_hidden = !listed.include?("karafka_delete_topic")

assert(kept_listed, "Kept tool not listed")
assert(disabled_hidden, "Disabled tool still listed")

# A save cannot remove a tool the boot config does not enable from the disabled list, so it
# stays disabled when the boot config enables it
Karafka::Web.config.mcp.changing_tools = %w[karafka_pause_topic]

response = ui.post(
  "/settings",
  same_origin.merge(
    params: {
      version: "1",
      changing_tools: { "karafka_pause_topic" => "on", "karafka_delete_topic" => "on" }
    }
  )
)

assert_equal(302, response.status, "Save naming a tool outside the boot config status")

Karafka::Web.config.mcp.changing_tools = %w[karafka_pause_topic karafka_delete_topic]
ceiling_kept = !tools.call.include?("karafka_delete_topic")

assert(ceiling_kept, "Save enabled a tool the boot config does not")

# A tool the boot config gains after a save is on and the page can turn it off
Karafka::Web.config.mcp.changing_tools =
  %w[karafka_pause_topic karafka_delete_topic karafka_resume_topic]

gained_listed = tools.call.include?("karafka_resume_topic")

assert(gained_listed, "Tool gained by the boot config after a save is not on")

response = ui.post(
  "/settings",
  same_origin.merge(
    params: {
      version: "2",
      changing_tools: {
        "karafka_pause_topic" => "on",
        "karafka_delete_topic" => "off",
        "karafka_resume_topic" => "off"
      }
    }
  )
)

assert_equal(302, response.status, "Turning the gained tool off status")

listed = tools.call
resume_hidden = !listed.include?("karafka_resume_topic")
pause_listed = listed.include?("karafka_pause_topic")

assert(resume_hidden, "Tool turned off on the page still listed")
assert(pause_listed, "Kept tool not listed after the last save")
