# frozen_string_literal: true

# Verifies the Pro consumer group admin actions end to end against Kafka: previewing and applying an
# offsets reset, copying, renaming and deleting a consumer group without members, with policies
# that allow them.
#
# Needs Kafka at `KAFKA_BOOTSTRAP_SERVERS` (default: 127.0.0.1:9092) and a Pro license in
# `KARAFKA_PRO_LICENSE_TOKEN`. Without a license it passes without checking anything, because
# Pro cannot load without one.

require "bundler/setup"
require "securerandom"
require "rack/mock"

require_relative "pro_license_helper"
require "karafka"
require "karafka/web"
require_relative "helper"

include IntegrationHelper

suffix = SecureRandom.hex(6)
topic = "it-pro-cg-admin-#{suffix}"
group = "it-pro-cg-admin-group-#{suffix}"
copy = "#{group}-copy"
renamed = "#{group}-renamed"

class KarafkaApp < Karafka::App
  setup do |config|
    config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
    config.client_id = "it-pro-cg-admin-#{SecureRandom.hex(6)}"
  end
end

allow_all = Class.new(Karafka::Web::Pro::Ui::Lib::Policies::ConsumerGroups) do
  def reset_offsets?(_consumer_group_id)
    true
  end

  def copy?(_consumer_group_id)
    true
  end

  def rename?(_consumer_group_id)
    true
  end

  def delete?(_consumer_group_id)
    true
  end
end

Karafka::Web.setup do |config|
  config.group_id = "it-pro-cg-admin-#{suffix}"
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.ui.policies.consumer_groups = allow_all.new
  config.topics.errors.name = "it-pro-cg-admin-errors-#{suffix}"
  config.topics.consumers.reports.name = "it-pro-cg-admin-reports-#{suffix}"
  config.topics.consumers.states.name = "it-pro-cg-admin-states-#{suffix}"
  config.topics.consumers.metrics.name = "it-pro-cg-admin-metrics-#{suffix}"
  config.topics.consumers.commands.name = "it-pro-cg-admin-commands-#{suffix}"
end

Karafka::Web.enable!

Karafka::Admin.create_topic(topic, 2, 1)
10.times { |i| Karafka.producer.produce_sync(topic: topic, payload: i.to_s, partition: i % 2) }
Karafka::Admin.seek_consumer_group(group, { topic => { 0 => 1, 1 => 2 } })

app = Rack::MockRequest.new(Karafka::Web::Pro::Ui::App)
post_env = { "HTTP_SEC_FETCH_SITE" => "same-origin" }
committed = ->(id) { Karafka::Admin.read_committed_offsets(id).fetch(id) }
gone = ->(id) { Karafka::Admin.list_consumer_groups.none? { |g| g[:group_id] == id } }

preview = app.get("/health/consumer_groups/#{group}/reset?topic=#{topic}&offset_type=latest")

assert_equal(200, preview.status, "Reset preview status")
assert_equal(1, preview.body.scan("New offset").size, "Reset preview shows the new offsets")
assert_equal({ topic => { 0 => 1, 1 => 2 } }, committed.call(group), "Offsets after the preview")

reset = app.post(
  "/health/consumer_groups/#{group}/reset",
  post_env.merge(params: { topic: topic, offset_type: "latest" })
)

assert_equal(302, reset.status, "Reset status")
assert_equal({ topic => { 0 => 5, 1 => 5 } }, committed.call(group), "Offsets after the reset")

copied = app.post("/health/consumer_groups/#{group}/copy", post_env.merge(params: { target: copy }))

assert_equal(302, copied.status, "Copy status")
assert_equal({ topic => { 0 => 5, 1 => 5 } }, committed.call(copy), "Offsets of the copy")

renamed_response = app.post(
  "/health/consumer_groups/#{copy}/rename",
  post_env.merge(params: { target: renamed })
)

assert_equal(302, renamed_response.status, "Rename status")
assert_equal({ topic => { 0 => 5, 1 => 5 } }, committed.call(renamed), "Offsets of the renamed group")
assert(gone.call(copy), "The renamed group source is deleted")

[group, renamed].each do |id|
  deleted = app.delete("/health/consumer_groups/#{id}/delete", post_env)

  assert_equal(302, deleted.status, "Delete status of #{id}")
  assert(gone.call(id), "Consumer group #{id} is deleted")
end
