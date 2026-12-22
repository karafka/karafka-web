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

  let(:topic_name) { create_topic }
  let(:arguments) { { topic_name: topic_name, partition: 0, offset: 4 } }
  let(:policy) { Karafka::Web.config.ui.policies.messages }
  let(:low) { Karafka::Admin.read_watermark_offsets(topic_name, 0).first }

  before do
    Karafka::Web.config.topics.trails.name = audit_topic
    Karafka::Web.config.mcp.changing_tools = [described_class.name]
    failing.stubs(:produce_sync).raises(WaterDrop::Errors::ProduceError)
    produce_many(topic_name, Array.new(10, &:to_s))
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
    it "refuses the call without deleting messages" do
      assert_equal("The messages policy denies deleting messages of this partition", tool_error)
      assert_equal(0, low)
      assert_equal(%w[rejected], records.map { |record| record["outcome"] })
    end
  end

  context "when the policy allows it" do
    before { policy.stubs(:delete_records?).returns(true) }

    context "when the offset is past the end of the partition" do
      let(:arguments) { { topic_name: topic_name, partition: 0, offset: 100 } }

      it "fails without deleting messages" do
        assert(result["isError"])
        assert_equal(0, low)
      end
    end

    context "when there is nothing below the offset" do
      let(:arguments) { { topic_name: topic_name, partition: 0, offset: 0 } }

      it { assert(result["isError"]) }
    end

    context "when the audit intent cannot be written" do
      before { Karafka::Web.producers.stubs(:fully_acked).returns(failing) }

      it "refuses the call without deleting messages" do
        assert_equal("Audit log is not available, the call was refused", rpc_error["message"])
        assert_equal(0, low)
      end
    end

    context "when it is a dry run" do
      let(:arguments) { { topic_name: topic_name, partition: 0, offset: 4, dry_run: true } }

      it "tells what it would delete without deleting" do
        assert_equal(
          { "dry_run" => true, "deleted" => false, "from" => 0, "to" => 3, "count" => 4 },
          data.slice("dry_run", "deleted", "from", "to", "count")
        )
        assert_equal(0, low)
      end
    end

    context "when called" do
      it "deletes the messages below the offset and audits it" do
        assert_equal(
          { "from" => 0, "to" => 3, "count" => 4 },
          data.slice("from", "to", "count")
        )
        assert_equal(4, low)
        assert_equal(%w[intent result], records.map { |record| record["type"] })
        assert_equal("ok", records.last["outcome"])
      end
    end
  end

  context "when the requests policy denies the matching Web UI request" do
    let(:requested) { [] }

    before do
      policy.stubs(:delete_records?).returns(true)

      Karafka::Web.config.ui.policies.requests
        .stubs(:allow?)
        .with { |env| requested << env.values_at("REQUEST_METHOD", "PATH_INFO") }
        .returns(false)
    end

    it "refuses the call and writes the rejection" do
      path = "/explorer/messages/#{topic_name}/0/4/delete"

      assert_equal("The requests policy denies DELETE #{path}", tool_error)
      assert_equal(["DELETE", path], requested.first)
      assert_equal(0, low)
      assert_equal(%w[rejected], records.map { |record| record["outcome"] })
    end
  end
end
