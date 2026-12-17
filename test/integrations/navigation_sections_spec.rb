# frozen_string_literal: true

# Verifies that the OSS Web UI renders the sidebar grouped into the Applications, Kafka and
# Messages sections, in order, with the Pro-only Groups item gated, and that the consumer groups
# paths of the Pro Groups view show the Pro info page instead of a 404.

require "bundler/setup"
require "karafka/web"
require "rack/mock"
require "securerandom"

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

exit(1) unless status == 200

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

exit(1) if positions.any?(&:nil?)
exit(1) unless positions.sort == positions
exit(1) if html.include?('href="/consumer_groups"')

%w[/consumer_groups /consumer_groups/my-group/overview].each do |path|
  status, = fetch(path)

  exit(1) unless status == 402
end
