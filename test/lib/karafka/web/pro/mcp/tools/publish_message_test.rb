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

  let(:topic) { create_topic(partitions: 2) }
  let(:arguments) { { topic_name: topic, payload: "hello", key: "k1", partition: 1, headers: { "a" => "b" } } }
  let(:policy) { Karafka::Web.config.ui.policies.messages }
  let(:messages) { Karafka::Admin.read_topic(topic, 1, 10) }

  before do
    Karafka::Web.config.topics.trails.name = audit_topic
    Karafka::Web.config.mcp.changing_tools = [described_class.name]
    failing.stubs(:produce_sync).raises(WaterDrop::Errors::ProduceError)
  end

  after { Karafka::Web.config.mcp.changing_tools = [] }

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
    refute(annotations[:idempotentHint])
  end

  context "when the messages policy denies it" do
    before { policy.stubs(:publish?).returns(false) }

    it "refuses the call without publishing" do
      assert_equal("The messages policy denies publishing to this topic", tool_error)
      assert_empty(messages)
      assert_equal(%w[rejected], records.map { |record| record["outcome"] })
    end
  end

  context "when it targets the audit topic" do
    let(:arguments) { { topic_name: audit_topic, payload: "x" } }

    it { assert_equal("The trails topic cannot be changed through MCP", tool_error) }
  end

  context "when the topic does not exist" do
    let(:arguments) { { topic_name: SecureRandom.uuid, payload: "x" } }

    it { assert(result["isError"]) }
  end

  context "when the partition does not exist" do
    let(:arguments) { { topic_name: topic, payload: "x", partition: 5 } }

    it "fails as the Web UI form without publishing" do
      assert(result["isError"])
      assert_empty(messages)
    end
  end

  context "when the audit intent cannot be written" do
    before { Karafka::Web.producers.stubs(:fully_acked).returns(failing) }

    it "refuses the call without publishing" do
      assert_equal("Audit log is not available, the call was refused", rpc_error["message"])
      assert_empty(messages)
    end
  end

  context "when called" do
    it "publishes the message and audits it" do
      assert_equal({ "topic_name" => topic, "partition" => 1, "offset" => 0 }, data)

      message = messages.first

      assert_equal("hello", message.raw_payload)
      assert_equal("k1", message.raw_key)
      assert_equal({ "a" => "b" }, message.raw_headers)
      assert_equal(%w[intent result], records.map { |record| record["type"] })
      assert_equal("ok", records.last["outcome"])
    end
  end

  context "when a header would break the Web UI form it goes through" do
    [{ "a" => "b\nc: d" }, { "a\nb" => "c" }, { "a:b" => "c" }, { "" => "c" }, { "a" => 1 }, "a: b",
      { "sig" => " padded" }, { "sig" => "padded\t" }, { " a" => "1" }, { "a" => "1", "a " => "2" }, { " " => "c" }].each do |headers|
      context "when headers are #{headers.inspect}" do
        let(:arguments) { { topic_name: topic, payload: "x", partition: 1, headers: headers } }

        it "refuses the call without publishing" do
          assert_includes(tool_error, "headers must be an object with string values")
          assert_empty(messages)
        end
      end
    end
  end

  context "when the headers have whitespace that the Web UI form keeps" do
    let(:headers) { { "a b" => "c  d", "e" => "" } }
    let(:arguments) { { topic_name: topic, payload: "x", partition: 1, headers: headers } }

    it "publishes them unchanged" do
      refute(result["isError"])
      assert_equal(headers, messages.first.raw_headers)
    end
  end

  context "when the key is empty" do
    let(:arguments) { { topic_name: topic, payload: "x", partition: 1, key: "" } }

    it "refuses the call instead of publishing without a key" do
      assert_includes(tool_error, "key must be a non-empty string")
      assert_empty(messages)
    end
  end

  context "when it is a tombstone" do
    let(:arguments) { { topic_name: topic, key: "k1", partition: 1, tombstone: true } }

    it "publishes a null payload" do
      refute(result["isError"])
      assert_nil(messages.first.raw_payload)
      assert_equal("k1", messages.first.raw_key)
    end
  end

  context "when the topic is routed and the payload does not match its deserializer" do
    let(:arguments) { { topic_name: topic, payload: "{ not valid json", partition: 1 } }

    before do
      topic_name = topic
      draw_routes { topic(topic_name) { consumer Karafka::BaseConsumer } }
    end

    it "fails as the Web UI form without publishing" do
      assert(result["isError"])
      assert_includes(result.dig("content", 0, "text"), "does not match what the topic")
      assert_empty(messages)
    end

    context "when the payload validation is skipped" do
      let(:arguments) { { topic_name: topic, payload: "{ not valid json", partition: 1, skip_validation: true } }

      it "publishes it anyway" do
        refute(result["isError"])
        assert_equal("{ not valid json", messages.first.raw_payload)
      end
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
      assert_equal("The requests policy denies POST /explorer/messages/#{topic}/publish", tool_error)
      assert_equal(["POST", "/explorer/messages/#{topic}/publish"], requested.first)
      assert_empty(messages)
      assert_equal(%w[rejected], records.map { |record| record["outcome"] })
    end
  end
end
