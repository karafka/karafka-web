# frozen_string_literal: true

# Verifies that the OSS Web UI renders the sidebar grouped into the Applications, Kafka and
# Messages sections, in order, with the Pro-only Groups item gated, and that the consumer groups
# paths of the Pro Groups view show the Pro info page instead of a 404.

require "bundler/setup"
require "karafka/web"
require "rack/mock"
require "securerandom"
require_relative "helper"

include IntegrationHelper

Karafka::Web.setup do |config|
  config.ui.sessions.secret = SecureRandom.hex(64)
end

# @param path [String] path to request from the OSS app
# @return [Array<Integer, String>] status and body
def fetch(path)
  status, _headers, body = Karafka::Web::Ui::App.call(Rack::MockRequest.env_for(path))
  html = +""
  body.each { |chunk| html << chunk }

  [status, html.force_encoding(Encoding::UTF_8)]
end

status, html = fetch("/support")

assert_equal(200, status, "GET /support should render")

labels = [
  "Dashboard",
  "Applications", "Consumers", "Jobs", "Routing", "Health",
  "Kafka", "Cluster", "Topics", "Groups",
  "Messages", "Explorer", "Errors", "DLQ", "Recurring Tasks", "Scheduled Messages",
  "Status", "Support"
]

positions = labels.map do |label|
  html.index(%(<span class="sidebar-nav-item-label">#{label}</span>)) ||
    html.index(%(<li class="sidebar-nav-section">#{label}</li>))
end

assert(positions.none?(&:nil?), "Every nav item and section should render: #{positions.inspect}")
assert_equal(positions.sort, positions, "Nav items and sections should render in order")
gated = !html.include?('href="/consumer_groups"')

assert(gated, "Groups should be a gated item in OSS")

%w[/consumer_groups /consumer_groups/my-group/overview].each do |path|
  status, = fetch(path)

  assert_equal(402, status, "GET #{path} should show the Pro info page in OSS")
end

puts "Navigation sections: OK"
