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
  let(:consumer_group_id) { SecureRandom.uuid }
  let(:arguments) { { consumer_group_id: consumer_group_id, topic_name: topic_name } }
  let(:policy) { Karafka::Web.config.ui.policies.consumer_groups }
  let(:committed) do
    Karafka::Admin
      .read_lags_with_offsets({ consumer_group_id => [topic_name] })
      .dig(consumer_group_id, topic_name)
      .transform_values { |details| details[:offset] }
  end

  before do
    Karafka::Web.config.topics.trails.name = audit_topic
    Karafka::Web.config.mcp.changing_tools = [described_class.name]
    failing.stubs(:produce_sync).raises(WaterDrop::Errors::ProduceError)
    produce_many(topic_name, Array.new(30, &:to_s), partition: 1)
    Karafka::Admin.seek_consumer_group(consumer_group_id, { topic_name => { 0 => 1, 1 => 2 } })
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
    assert(annotations[:idempotentHint])
  end

  context "when the default policy denies it" do
    it "refuses the call without deleting the offsets" do
      assert_equal("The consumer groups policy denies deleting these offsets", tool_error)
      assert_equal({ 0 => 1, 1 => 2 }, committed)
      assert_equal(%w[rejected], records.map { |record| record["outcome"] })
    end
  end

  context "when the policy allows it" do
    before { policy.stubs(:delete_offsets?).returns(true) }

    context "when the consumer group does not exist" do
      let(:arguments) { { consumer_group_id: SecureRandom.uuid, topic_name: topic_name } }

      it { assert(result["isError"]) }
    end

    context "when the topic does not exist" do
      let(:arguments) { { consumer_group_id: consumer_group_id, topic_name: SecureRandom.uuid } }

      it "fails without deleting the offsets" do
        assert(result["isError"])
        assert_equal("Topic #{arguments[:topic_name]} does not exist", result.dig("content", 0, "text"))
        assert_equal({ 0 => 1, 1 => 2 }, committed)
      end
    end

    context "when the consumer group consumes the topic" do
      before do
        Karafka::Admin
          .stubs(:delete_consumer_group_offsets)
          .raises(Karafka::Errors::ConsumerGroupSubscribedToTopicError)
      end

      it "fails without deleting the offsets" do
        assert(result["isError"])
        assert_equal(
          "Consumer group #{consumer_group_id} consumes #{topic_name}: stop its consumers first",
          result.dig("content", 0, "text")
        )
        assert_equal({ 0 => 1, 1 => 2 }, committed)
        assert_equal("tool_error", records.last["outcome"])
      end
    end

    context "when the consumer group has a live member" do
      let(:member) do
        Rdkafka::Config.new(
          "bootstrap.servers": "127.0.0.1:9092",
          "group.id": consumer_group_id,
          "enable.auto.commit": false
        ).consumer
      end

      before do
        member.subscribe(topic_name)
        member.poll(100) while member.assignment.empty?
      end

      after { member.close }

      it "refuses to delete the offsets" do
        assert_includes(tool_error, "consumes #{topic_name}: stop its consumers first")
        assert_equal({ 0 => 1, 1 => 2 }, committed)
      end

      context "when it is a dry run" do
        let(:arguments) { { consumer_group_id: consumer_group_id, topic_name: topic_name, dry_run: true } }

        it "returns the offsets, as the description says that it does not check the members" do
          assert(data["dry_run"])
          assert_equal([1, 2], data["partitions"].map { |partition| partition["offset"] })
          assert_includes(described_class.description, "which the dry run does not check")
          assert_includes(
            described_class.properties.dig(:dry_run, :description),
            "does not check whether the group consumes the topic"
          )
        end
      end
    end

    context "when the audit intent cannot be written" do
      before { Karafka::Web.producers.stubs(:fully_acked).returns(failing) }

      it "refuses the call without deleting the offsets" do
        assert_equal("Audit log is not available, the call was refused", rpc_error["message"])
        assert_equal({ 0 => 1, 1 => 2 }, committed)
      end
    end

    context "when it is a dry run" do
      let(:arguments) { { consumer_group_id: consumer_group_id, topic_name: topic_name, dry_run: true } }

      it "tells what it would delete without deleting" do
        assert(data["dry_run"])
        refute(data["deleted"])
        assert_equal([1, 2], data["partitions"].map { |partition| partition["offset"] })
        assert_equal({ 0 => 1, 1 => 2 }, committed)
      end
    end

    context "when called" do
      it "deletes the offsets and audits it" do
        structured = data

        assert_equal([1, 2], structured["partitions"].map { |partition| partition["offset"] })
        assert_equal({ 0 => -1, 1 => -1 }, committed)
        assert_equal(%w[intent result], records.map { |record| record["type"] })
        assert_equal("ok", records.last["outcome"])
      end
    end
  end

  context "when the requests policy denies the matching Web UI request" do
    let(:requested) { [] }

    before do
      policy.stubs(:delete_offsets?).returns(true)

      Karafka::Web.config.ui.policies.requests
        .stubs(:allow?)
        .with { |env| requested << env.values_at("REQUEST_METHOD", "PATH_INFO") }
        .returns(false)
    end

    it "refuses the call and writes the rejection" do
      path = "/health/consumer_groups/#{consumer_group_id}/topics/#{topic_name}/delete"

      assert_equal("The requests policy denies DELETE #{path}", tool_error)
      assert_equal(["DELETE", path], requested.first)
      assert_equal({ 0 => 1, 1 => 2 }, committed)
      assert_equal(%w[rejected], records.map { |record| record["outcome"] })
    end
  end
end
