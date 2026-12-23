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

describe_current do
  include McpToolsHelper

  let(:consumer_group_id) { "example_app6_app" }
  let(:topic_name) { "default" }
  let(:states_topic) { shared_topic(:states) }
  let(:reports_topic) { shared_topic(:reports) }
  let(:base_arguments) { { consumer_group_id: consumer_group_id, topic_name: topic_name, duration: 0, prevent_override: true } }
  let(:arguments) { base_arguments }

  let(:commands_topic) { shared_topic(:commands) }
  let(:commands) do
    messages_since_start(commands_topic, 10).map(&:payload)
  end

  before do
    Karafka::Web.config.topics.trails.name = audit_topic
    Karafka::Web.config.mcp.changing_tools = [described_class.name]
    failing.stubs(:produce_sync).raises(WaterDrop::Errors::ProduceError)
    Karafka::Web.config.topics.consumers.commands.name = commands_topic
    Karafka::Web.config.commanding.active = true
    Karafka::Web.config.topics.consumers.states.name = states_topic
    Karafka::Web.config.topics.consumers.reports.name = reports_topic

    produce(states_topic, Fixtures.consumers_states_file)
    produce(reports_topic, Fixtures.consumers_reports_file)
  end

  after do
    Karafka::Web.config.mcp.changing_tools = []
    Karafka::Web.config.commanding.active = false
  end

  context "when changing tools are not enabled" do
    before { Karafka::Web.config.mcp.changing_tools = [] }

    it "is neither listed nor callable" do
      refute_includes(listed, described_class.name)
      assert_equal(described_class.disabled_reason, tool_error)
      assert_equal(%w[rejected], records.map { |record| record["outcome"] })
    end
  end

  context "when the operate preset is enabled" do
    before { Karafka::Web.config.mcp.changing_tools = :operate }

    it { assert_includes(listed, described_class.name) }
  end

  it "is annotated as a changing tool" do
    annotations = described_class.definition.fetch(:annotations)

    refute(annotations[:readOnlyHint])
    refute(annotations[:destructiveHint])
    refute(annotations[:idempotentHint])
  end

  context "when commanding is disabled" do
    before { Karafka::Web.config.commanding.active = false }

    it "refuses the call without sending a command" do
      assert_equal("Commanding is disabled", tool_error)
      assert_empty(commands)
      assert_equal(%w[rejected], records.map { |record| record["outcome"] })
    end
  end

  context "when commanding is disabled in the runtime settings" do
    before do
      Karafka::Web.config.ui.settings.active = true
      Karafka::Web::Pro::Settings::Store.stubs(:current).returns(
        { version: 1, settings: { commanding: { active: false } } }
      )
    end

    it "refuses the call without sending a command" do
      assert_equal(
        "Commanding is disabled in the runtime settings of the Web UI",
        tool_error
      )
      assert_empty(commands)
    end
  end

  context "when the audit intent cannot be written" do
    before { Karafka::Web.producers.stubs(:fully_acked).returns(failing) }

    it "refuses the call without sending a command" do
      assert_equal("Audit log is not available, the call was refused", rpc_error["message"])
      assert_empty(commands)
    end
  end

  context "when duration is not an integer" do
    let(:base_arguments) { { consumer_group_id: consumer_group_id, topic_name: topic_name, duration: -1 } }

    it "refuses the call without sending a command" do
      assert_equal("duration must be an integer that is 0 or greater", tool_error)
      assert_empty(commands)
    end
  end

  context "when called" do
    it "sends the same command as the Web UI action" do
      refute(result["isError"])
      wait_for_messages(commands_topic)
      command = commands.last

      assert_equal({
        name: "topics.pause",
        consumer_group_id: consumer_group_id,
        topic: topic_name,
        duration: 0,
        prevent_override: true
      }, command[:command])
      assert_equal({ consumer_group_id: consumer_group_id, topic: topic_name }, command[:matchers])
    end

    it "writes the intent and the outcome to the audit log" do
      refute(result["isError"])
      assert_equal(%w[intent result], records.map { |record| record["type"] })
      assert_equal("ok", records.last["outcome"])
    end
  end

  context "when the requests policy denies the matching Web UI request" do
    let(:requested) { [] }

    before do
      Karafka::Web.config.ui.policies.requests
        .stubs(:allow?)
        .with { |env| requested << env.values_at("REQUEST_METHOD", "PATH_INFO") }
        .returns(false)
    end

    it "refuses the call and writes the rejection" do
      assert_equal("The requests policy denies POST /consumers/topics/#{consumer_group_id}/#{topic_name}/pause", tool_error)
      assert_equal(["POST", "/consumers/topics/#{consumer_group_id}/#{topic_name}/pause"], requested.first)
      assert_equal(%w[rejected], records.map { |record| record["outcome"] })
    end
  end

  context "when consumers do not report the target" do
    let(:consumer_group_id) { "unknown-group" }

    it "fails without sending a command" do
      assert(result["isError"])
      assert_includes(result.dig("content", 0, "text"), "Consumers do not report")
      assert_empty(commands)
    end
  end
end
