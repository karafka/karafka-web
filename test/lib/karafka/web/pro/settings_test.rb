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
  let(:config) { Karafka::Web.config }
  let(:store) { Karafka::Web::Pro::Settings::Store }
  let(:pause) { Karafka::Web::Pro::Mcp::Tools::PauseTopic }
  let(:delete) { Karafka::Web::Pro::Mcp::Tools::DeleteTopic }
  let(:boot_tools) { [pause.name, delete.name] }

  before do
    config.mcp.changing_tools = boot_tools
    config.mcp.messages.active = true
  end

  after do
    config.mcp.changing_tools = []
    config.mcp.messages.active = false
  end

  describe "#post_setup" do
    context "when the settings config is valid" do
      it { assert(described_class.post_setup(config)) }
    end

    context "when the settings topic name is invalid" do
      before { config.topics.settings.name = "invalid topic!" }

      it "expect to raise" do
        assert_raises(Karafka::Errors::InvalidConfigurationError) do
          described_class.post_setup(config)
        end
      end
    end

    context "when the settings active flag is not a boolean" do
      before { config.ui.settings.active = "yes" }

      after { config.ui.settings.active = false }

      it "expect to raise" do
        assert_raises(Karafka::Errors::InvalidConfigurationError) do
          described_class.post_setup(config)
        end
      end
    end
  end

  context "when the runtime settings are off" do
    before { store.expects(:read).never }

    it "expect the boot config alone to apply" do
      assert(described_class.tool_enabled?(pause))
      assert(described_class.tool_enabled?(delete))
      assert(described_class.messages_active?)
      assert(Karafka::Web::Pro::Mcp::Tools::TopicMessages.available?)
      assert(pause.enabled?)
      assert(delete.enabled?)
    end
  end

  context "when the runtime settings are on" do
    let(:document) { { version: 0, settings: {} } }

    before do
      config.ui.settings.active = true
      store.stubs(:current).returns(document)
    end

    context "when the topic has no record" do
      it "expect boot values" do
        assert(described_class.tool_enabled?(pause))
        assert(described_class.tool_enabled?(delete))
        assert(described_class.messages_active?)
      end
    end

    context "when the record narrows the boot config" do
      let(:document) do
        {
          version: 1,
          settings: { mcp: { changing_tools: [pause.name], messages: { active: false } } }
        }
      end

      it "expect only the tools it keeps to be enabled" do
        assert(pause.enabled?)
        refute(delete.enabled?)
        refute(described_class.messages_active?)
        refute(Karafka::Web::Pro::Mcp::Tools::TopicMessages.available?)
        assert_equal(
          { mcp: { changing_tools: [pause.name], messages: { active: false } } },
          described_class.effective
        )
      end
    end

    context "when the record names a tool the boot config does not enable" do
      let(:boot_tools) { [pause.name] }
      let(:document) do
        {
          version: 1,
          settings: { mcp: { changing_tools: [pause.name, delete.name], messages: { active: true } } }
        }
      end

      before { config.mcp.messages.active = false }

      it "expect the boot config to stay the ceiling" do
        assert(pause.enabled?)
        refute(delete.enabled?)
        assert_equal(
          { mcp: { changing_tools: [pause.name], messages: { active: false } } },
          described_class.effective
        )
      end
    end

    context "when the settings cannot be read" do
      let(:document) { false }

      it "expect destructive tools to be disabled and the others to keep boot values" do
        assert(pause.enabled?)
        refute(delete.enabled?)
        assert(described_class.messages_active?)
      end
    end
  end
end
