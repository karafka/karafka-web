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
  let(:audit_topic) { Karafka::Web.config.topics.trails.name }
  let(:other_topic) { generate_topic_name }
  let(:tool_class) do
    operation = tool_operation

    Class.new(Karafka::Web::Pro::Mcp::Tools::Base) do
      tool(
        "karafka_test_change",
        "Test changing tool",
        contract: Karafka::Web::Pro::Mcp::Tools::Contracts::NoArguments.new,
        operation: operation
      )

      attr_writer :topics

      def topics
        @topics || []
      end
    end
  end
  let(:tool) { tool_class.new({}) }

  Karafka::Web::Pro::Mcp::Guard::OPERATIONS.each do |operation|
    context "when #{operation} tool targets the audit topic" do
      let(:tool_operation) { operation }

      before { tool.topics = [other_topic, audit_topic] }

      it do
        error = assert_raises(Karafka::Web::Errors::Mcp::PolicyDeniedError) do
          described_class.check!(tool)
        end

        assert_equal("The trails topic cannot be changed through MCP", error.message)
      end
    end

    context "when #{operation} tool targets the settings topic" do
      let(:tool_operation) { operation }

      before { tool.topics = [other_topic, Karafka::Web.config.topics.settings.name] }

      it do
        error = assert_raises(Karafka::Web::Errors::Mcp::PolicyDeniedError) do
          described_class.check!(tool)
        end

        assert_equal("The settings topic cannot be changed through MCP", error.message)
      end
    end

    context "when #{operation} tool targets other topics" do
      let(:tool_operation) { operation }

      before { tool.topics = [other_topic] }

      it { assert_nil(described_class.check!(tool)) }
    end
  end

  context "when a tool that does not send commands targets a topic of Karafka" do
    let(:tool_operation) { :produce }
    let(:scheduled_topic) { generate_topic_name }

    before do
      scheduled = scheduled_topic
      draw_routes { scheduled_messages(scheduled) }
    end

    it "refuses each of them" do
      consumers = Karafka::Web.config.topics.consumers
      recurring = Karafka::App.config.recurring_tasks.topics

      [
        Karafka::Web.config.topics.errors.name,
        consumers.reports.name,
        consumers.states.name,
        consumers.metrics.name,
        consumers.commands.name,
        recurring.schedules.name,
        recurring.logs.name,
        scheduled_topic,
        "#{scheduled_topic}_states",
        "__consumer_offsets"
      ].each do |topic|
        tool.topics = [other_topic, topic]

        error = assert_raises(Karafka::Web::Errors::Mcp::PolicyDeniedError, topic) do
          described_class.check!(tool)
        end

        assert_equal(
          "Topic #{topic} is internal to Karafka and cannot be changed through MCP",
          error.message
        )
      end
    end
  end

  context "when a tool sends commands" do
    let(:tool_operation) { :produce }

    before { tool_class.stubs(:dispatches_commands?).returns(true) }

    it "lets it write to the commands topics only" do
      tool.topics = [Karafka::Web.config.topics.consumers.commands.name]

      assert_nil(described_class.check!(tool))

      tool.topics = [Karafka::App.config.recurring_tasks.topics.schedules.name]

      assert_nil(described_class.check!(tool))

      tool.topics = [Karafka::Web.config.topics.errors.name]

      assert_raises(Karafka::Web::Errors::Mcp::PolicyDeniedError) { described_class.check!(tool) }
    end
  end

  context "when changing tool names no topics" do
    let(:tool_operation) { :delete_topic }

    it do
      error = assert_raises(Karafka::Web::Errors::Mcp::PolicyDeniedError) do
        described_class.check!(tool)
      end

      assert_equal("Changing tool does not name the topics it changes", error.message)
    end
  end

  context "when changing tool does not override the topics" do
    let(:tool_operation) { :delete_topic }
    let(:tool) do
      Class.new(Karafka::Web::Pro::Mcp::Tools::Base) do
        tool(
          "karafka_test_change",
          "Test changing tool",
          contract: Karafka::Web::Pro::Mcp::Tools::Contracts::NoArguments.new,
          operation: :delete_topic
        )
      end.new({})
    end

    it do
      assert_raises(Karafka::Web::Errors::Mcp::PolicyDeniedError) { described_class.check!(tool) }
    end
  end

  context "when tool declares an unknown operation" do
    let(:tool_operation) { :truncate }

    it do
      assert_raises(Karafka::Web::Errors::Mcp::PolicyDeniedError) { described_class.check!(tool) }
    end
  end

  context "when audit topic name is changed" do
    let(:tool_operation) { :produce }

    before do
      Karafka::Web.config.topics.trails.name = other_topic
      tool.topics = [other_topic]
    end

    it do
      assert_raises(Karafka::Web::Errors::Mcp::PolicyDeniedError) { described_class.check!(tool) }
    end
  end
end
