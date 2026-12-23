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

  let(:topic_name) { create_topic(partitions: 2) }
  let(:arguments) { { topic_name: topic_name, expected_partition_count: 2 } }
  let(:exists?) { Karafka::Admin.cluster_info.topics.any? { |details| details[:topic_name] == topic_name } }

  before do
    Karafka::Web.config.topics.trails.name = audit_topic
    Karafka::Web.config.mcp.changing_tools = [described_class.name]
    Karafka::Web.config.ui.topics.management.active = true
    failing.stubs(:produce_sync).raises(WaterDrop::Errors::ProduceError)
  end

  after do
    Karafka::Web.config.mcp.changing_tools = []
    Karafka::Web.config.ui.topics.management.active = true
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

    it "is neither listed nor callable" do
      refute_includes(listed, described_class.name)
      assert_equal(described_class.disabled_reason, tool_error)
    end
  end

  context "when enabled by its name" do
    it { assert_includes(listed, described_class.name) }
  end

  it "is annotated as a destructive tool" do
    annotations = described_class.definition.fetch(:annotations)

    refute(annotations[:readOnlyHint])
    assert(annotations[:destructiveHint])
    assert(annotations[:idempotentHint])
  end

  context "when topics management is disabled" do
    before { Karafka::Web.config.ui.topics.management.active = false }

    it "refuses the call without deleting the topic" do
      assert_equal("Topics management is disabled", tool_error)
      assert(exists?)
      assert_equal(%w[rejected], records.map { |record| record["outcome"] })
    end
  end

  context "when topics management is disabled in the runtime settings" do
    before do
      Karafka::Web.config.ui.settings.active = true
      Karafka::Web::Pro::Settings::Store.stubs(:current).returns(
        { version: 1, settings: { ui: { topics: { management: { active: false } } } } }
      )
    end

    it "refuses the call without deleting the topic" do
      assert_equal(
        "Topics management is disabled in the runtime settings of the Web UI",
        tool_error
      )
      assert(exists?)
    end
  end

  context "when internal topics are hidden in the runtime settings" do
    let(:arguments) { { topic_name: "__consumer_offsets", dry_run: true } }

    before do
      Karafka::Web.config.ui.visibility.internal_topics = true
      Karafka::Web.config.ui.settings.active = true
      Karafka::Web::Pro::Settings::Store.stubs(:current).returns(
        { version: 1, settings: { ui: { visibility: { internal_topics: false } } } }
      )
    end

    after do
      Karafka::Web.config.ui.visibility.internal_topics = false
      Karafka::Web.config.ui.settings.active = false
    end

    it { assert_equal("Internal topics are hidden in the Web UI", tool_error) }
  end

  context "when the topic is internal and internal topics are hidden" do
    let(:arguments) { { topic_name: "__consumer_offsets", dry_run: true } }

    it { assert_equal("Internal topics are hidden in the Web UI", tool_error) }
  end

  context "when it targets the audit topic" do
    let(:arguments) { { topic_name: audit_topic, dry_run: true } }

    it { assert_equal("The trails topic cannot be changed through MCP", tool_error) }
  end

  context "when the topic does not exist" do
    let(:arguments) { { topic_name: SecureRandom.uuid, expected_partition_count: 1 } }

    it { assert(result["isError"]) }
  end

  context "when the Kafka config is invalid" do
    before { Karafka::Admin.stubs(:delete_topic).raises(Rdkafka::Config::ConfigError, "invalid setting") }

    it "fails with the config error" do
      assert(result["isError"])
      assert_equal("Kafka request failed: invalid setting", result.dig("content", 0, "text"))
      assert(exists?)
    end
  end

  context "when the audit intent cannot be written" do
    before { Karafka::Web.producers.stubs(:fully_acked).returns(failing) }

    it "refuses the call without deleting the topic" do
      assert_equal("Audit log is not available, the call was refused", rpc_error["message"])
      assert(exists?)
    end
  end

  context "when it is a dry run" do
    let(:arguments) { { topic_name: topic_name, dry_run: true } }

    before { produce_many(topic_name, Array.new(3, &:to_s)) }

    it "tells what it would delete, audits it and keeps the topic" do
      assert_equal(
        {
          "dry_run" => true,
          "deleted" => false,
          "topic_name" => topic_name,
          "partition_count" => 2,
          "message_count" => 3
        },
        data
      )
      assert(exists?)
      assert_equal(%w[intent result], records.map { |record| record["type"] })
      assert(records.first.dig("arguments", "dry_run"))
    end
  end

  context "when the expected partition count is missing" do
    let(:arguments) { { topic_name: topic_name } }

    it "refuses the call without deleting the topic" do
      assert_equal("expected_partition_count must be present unless dry_run is true", tool_error)
      assert(exists?)
    end
  end

  context "when the expected partition count is wrong" do
    let(:arguments) { { topic_name: topic_name, expected_partition_count: 3 } }

    it "refuses the call without deleting the topic" do
      assert_includes(tool_error, "has 2 partitions and not 3")
      assert(exists?)
    end
  end

  context "when called" do
    it "deletes the topic and audits it" do
      assert_equal(
        { "deleted" => true, "topic_name" => topic_name, "partition_count" => 2 },
        data
      )
      refute(exists?)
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
      assert_equal("The requests policy denies DELETE /topics/#{topic_name}", tool_error)
      assert_equal(["DELETE", "/topics/#{topic_name}"], requested.first)
      assert(exists?)
      assert_equal(%w[rejected], records.map { |record| record["outcome"] })
    end
  end
end
