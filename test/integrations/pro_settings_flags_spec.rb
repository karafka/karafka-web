# frozen_string_literal: true

# Verifies the Pro runtime settings flags end to end: showing internal topics and removing that
# setting again changes what both the Web UI and the MCP server show, turning commanding off
# hides its MCP tools and refuses its Web UI pages, and the default policy refuses
# turning it back on.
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
settings_topic = "it-pro-settings-flags-#{suffix}"
internal_topic = "__it-pro-settings-flags-#{suffix}"

class KarafkaApp < Karafka::App
  setup do |config|
    config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
    config.client_id = "it-pro-settings-flags-#{SecureRandom.hex(6)}"
  end
end

Karafka::Web.setup do |config|
  config.group_id = "it-pro-settings-flags-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.topics.errors.name = "it-pro-settings-flags-errors-#{suffix}"
  config.topics.consumers.reports.name = "it-pro-settings-flags-reports-#{suffix}"
  config.topics.consumers.states.name = "it-pro-settings-flags-states-#{suffix}"
  config.topics.consumers.metrics.name = "it-pro-settings-flags-metrics-#{suffix}"
  config.topics.consumers.commands.name = "it-pro-settings-flags-commands-#{suffix}"
  config.topics.trails.name = "it-pro-settings-flags-trails-#{suffix}"
  config.topics.settings.name = settings_topic
  config.ui.settings.active = true
  config.ui.visibility.internal_topics = false
  config.mcp.changing_tools = %w[karafka_pause_topic]
end

$stdout = StringIO.new
Karafka::Web::Installer.new.migrate
$stdout = STDOUT

Karafka::Admin.create_topic(internal_topic, 1, 1)

# The topic name reaches the cluster metadata with a delay, and both the Web UI and the MCP tool
# read it from there
tries = 0
visible = false

until visible || tries >= 60
  visible = Karafka::Admin.cluster_info.topics.any? do |topic|
    topic[:topic_name] == internal_topic
  end

  break if visible

  tries += 1
  sleep(0.5)
end

assert(visible, "The internal topic never showed up in the cluster metadata")

ui = Rack::MockRequest.new(Karafka::Web::Pro::Ui::App)
mcp = Rack::MockRequest.new(Karafka::Web::Mcp::App)
# Browsers send it, and the Web UI refuses POSTs without a same-origin one
same_origin = { "HTTP_SEC_FETCH_SITE" => "same-origin" }

save = lambda do |version, fields|
  ui.post(
    "/settings",
    same_origin.merge(params: { version: version.to_s }.merge(fields))
  )
end

# The names the MCP topics tool returns for the topics of this run
mcp_topics = lambda do
  response = mcp.post(
    "/",
    "CONTENT_TYPE" => "application/json",
    "rack.input" => StringIO.new(
      {
        jsonrpc: "2.0",
        id: 1,
        method: "tools/call",
        params: { name: "karafka_topics", arguments: { "name_contains" => suffix } }
      }.to_json
    )
  )

  payload = JSON.parse(response.body)
  no_error = !payload.key?("error")

  assert(no_error, "MCP topics call error: #{payload["error"]}")

  result = payload.fetch("result")
  ok = !result.fetch("isError")

  assert(ok, "MCP topics call failed: #{result}")

  details = JSON.parse(result.dig("content", 0, "text"))
  details.fetch("topics").map { |topic| topic.fetch("topic_name") }
end

mcp_tools = lambda do
  response = mcp.post(
    "/",
    "CONTENT_TYPE" => "application/json",
    "rack.input" => StringIO.new({ jsonrpc: "2.0", id: 1, method: "tools/list" }.to_json)
  )

  JSON.parse(response.body).dig("result", "tools").map { |tool| tool["name"] }
end

ui_topics = lambda do
  ui.get("/topics?filter=#{suffix}").body.include?(internal_topic)
end

created = Karafka::Admin.cluster_info.topics.any? { |topic| topic[:topic_name] == settings_topic }

assert(created, "Migrate did not create the settings topic")

ui_hidden = !ui_topics.call
mcp_hidden = !mcp_topics.call.include?(internal_topic)

assert(ui_hidden, "Internal topic visible while the boot config hides it")
assert(mcp_hidden, "Internal topic listed by MCP while hidden")

response = save.call(0, internal_topics: "on")

assert_equal(302, response.status, "Making internal topics visible save status")

ui_shown = ui_topics.call
mcp_shown = mcp_topics.call.include?(internal_topic)

assert(ui_shown, "Internal topic hidden in the Web UI after it was made visible")
assert(mcp_shown, "Internal topic hidden by MCP after it was shown")

response = save.call(1, internal_topics: "")

assert_equal(302, response.status, "Removing the internal topics override save status")

ui_hidden = !ui_topics.call
mcp_hidden = !mcp_topics.call.include?(internal_topic)

assert(ui_hidden, "Internal topic visible after the override was removed")
assert(mcp_hidden, "Internal topic listed by MCP after removal")

listed = mcp_tools.call
pause_listed = listed.include?("karafka_pause_topic")
controls_ok = ui.get("/consumers/controls").status == 200

assert(pause_listed, "Commanding tool not listed before commanding was turned off")
assert(controls_ok, "Commanding page unavailable before commanding was turned off")

response = save.call(2, commanding_active: "off")

assert_equal(302, response.status, "Turning commanding off save status")

listed = mcp_tools.call
pause_hidden = !listed.include?("karafka_pause_topic")
status_listed = listed.include?("karafka_status")

assert(pause_hidden, "Commanding tool listed after commanding was turned off")
assert(status_listed, "Read-only tool hidden when commanding was turned off")
assert_equal(403, ui.get("/consumers/controls").status, "Commanding page status after off")

response = save.call(3, commanding_active: "on")

assert_equal(403, response.status, "The policy did not refuse turning commanding back on")

pause_hidden = !mcp_tools.call.include?("karafka_pause_topic")

assert(pause_hidden, "Commanding tool listed after the refusal")
