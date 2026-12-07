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
  let(:arguments) { { topic_name: topic_name } }
  let(:exists?) { Karafka::Admin.cluster_info.topics.any? { |details| details[:topic_name] == topic_name } }

  before do
    Karafka::Web.config.topics.mcp_audit.name = audit_topic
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
      assert_equal("Unknown tool: #{described_class.name}", rpc_error["message"])
      assert_equal(%w[rejected], records.map { |record| record["outcome"] })
    end
  end

  context "when the operate preset is enabled" do
    before { Karafka::Web.config.mcp.changing_tools = :operate }

    it "is neither listed nor callable" do
      refute_includes(listed, described_class.name)
      assert_equal("Unknown tool: #{described_class.name}", rpc_error["message"])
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
      assert_equal("Topics management is disabled", rpc_error["message"])
      assert(exists?)
      assert_equal(%w[rejected], records.map { |record| record["outcome"] })
    end
  end

  context "when the topic is internal and internal topics are hidden" do
    let(:arguments) { { topic_name: "__consumer_offsets" } }

    it { assert_equal("Internal topics are hidden in the Web UI", rpc_error["message"]) }
  end

  context "when it targets the audit topic" do
    let(:arguments) { { topic_name: audit_topic } }

    it { assert_equal("The MCP audit topic cannot be changed through MCP", rpc_error["message"]) }
  end

  context "when the topic does not exist" do
    let(:arguments) { { topic_name: SecureRandom.uuid } }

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

  context "when called" do
    it "deletes the topic and audits it" do
      assert_equal(
        { "deleted" => true, "topic_name" => topic_name, "partition_count" => 2 },
        result.fetch("structuredContent")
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
      assert_equal("The requests policy denies DELETE /topics/#{topic_name}", rpc_error["message"])
      assert_equal(["DELETE", "/topics/#{topic_name}"], requested.first)
      assert(exists?)
      assert_equal(%w[rejected], records.map { |record| record["outcome"] })
    end
  end
end
