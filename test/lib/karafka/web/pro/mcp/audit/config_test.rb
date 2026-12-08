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
  let(:topics) do
    lambda do
      Karafka::Web.config.ui.cache.clear
      Karafka::Web::Ui::Models::Cluster::Info.fetch.topics.map { |topic| topic[:topic_name] }
    end
  end

  let(:create) { Karafka::Web::Management::Actions::CreateTopics.new.call(1) }
  let(:mcp_audit_topic) { generate_topic_name }

  before do
    # Delete removes all the Web UI topics, so none of them may point at the shared ones
    Karafka::Web.config.topics.consumers.states.name = generate_topic_name
    Karafka::Web.config.topics.consumers.metrics.name = generate_topic_name
    Karafka::Web.config.topics.consumers.reports.name = generate_topic_name
    Karafka::Web.config.topics.consumers.commands.name = generate_topic_name
    Karafka::Web.config.topics.errors.name = generate_topic_name
    Karafka::Web.config.topics.mcp_audit.name = mcp_audit_topic
  end

  it "expect to be injected as the MCP audit topic settings" do
    assert_equal(described_class.config.to_h, Karafka::Web.config.topics.mcp_audit.to_h)
  end

  it "expect to keep the audit records for a year" do
    assert_equal(
      { "cleanup.policy": "delete", "retention.ms": 31_536_000_000 },
      described_class.config.config
    )
  end

  it "expect to be declared with the Web UI topics on enable" do
    declared = Karafka::App.declaratives.repository.find(TOPICS[5])

    refute_nil(declared)
    refute(declared.active?)
  end

  context "when the Web UI topics are created and the MCP audit topic exists" do
    let(:mcp_audit_topic) { create_topic }

    before { produce(mcp_audit_topic, {}.to_json) }

    it "expect not to create it again" do
      capture_io { create }

      assert_equal(1, Karafka::Admin.read_topic(mcp_audit_topic, 0, 100).size)
    end
  end

  context "when the Web UI topics are created and the MCP audit topic does not exist" do
    it "expect to create it with its configured topic config" do
      capture_io { create }

      assert_includes(topics.call, mcp_audit_topic)

      configs = Karafka::Admin::Configs
        .describe(Karafka::Admin::Configs::Resource.new(type: :topic, name: mcp_audit_topic))
        .first
        .configs
        .to_h { |config| [config.name, config.value] }

      assert_equal("delete", configs.fetch("cleanup.policy"))
      assert_equal("31536000000", configs.fetch("retention.ms"))
    end
  end

  context "when the Web UI topics are deleted" do
    let(:mcp_audit_topic) { create_topic }

    it "expect to remove it" do
      capture_io { Karafka::Web::Management::Actions::DeleteTopics.new.call }

      refute_includes(topics.call, mcp_audit_topic)
    end
  end

  context "when the Web UI topics are deleted for a reset" do
    let(:mcp_audit_topic) { create_topic }

    it "expect to keep it" do
      capture_io { Karafka::Web::Management::Actions::DeleteTopics.new.call(mcp_audit: false) }

      assert_includes(topics.call, mcp_audit_topic)
    end
  end
end
