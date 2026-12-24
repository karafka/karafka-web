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
      assert(pause.available?)
      assert(delete.available?)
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

    context "when the record disables one tool and the messages tools" do
      let(:document) do
        {
          version: 1,
          settings: { mcp: { disabled_changing_tools: [delete.name], messages: { active: false } } }
        }
      end

      it "expect only the tools it keeps to be enabled" do
        assert(pause.available?)
        refute(delete.available?)
        refute(described_class.messages_active?)
        refute(Karafka::Web::Pro::Mcp::Tools::TopicMessages.available?)
        assert_equal(
          { changing_tools: [pause.name], messages: { active: false } },
          described_class.effective[:mcp]
        )
      end
    end

    context "when the record disables nothing" do
      let(:document) do
        { version: 1, settings: { mcp: { disabled_changing_tools: [] } } }
      end

      it "expect all the boot tools to stay enabled" do
        assert(pause.available?)
        assert(delete.available?)
        assert(described_class.messages_active?)
      end
    end

    context "when the record disables a tool the boot config does not enable" do
      let(:boot_tools) { [pause.name] }
      let(:document) do
        {
          version: 1,
          settings: { mcp: { disabled_changing_tools: [delete.name], messages: { active: true } } }
        }
      end

      before { config.mcp.messages.active = false }

      it "expect the boot config to stay the ceiling" do
        assert(pause.available?)
        refute(delete.available?)
        assert_equal(
          { changing_tools: [pause.name], messages: { active: false } },
          described_class.effective[:mcp]
        )
      end
    end

    context "when the record stores the UI flags" do
      before { config.commanding.active = true }

      after { config.commanding.active = false }

      let(:document) do
        {
          version: 1,
          settings: {
            commanding: { active: false },
            ui: {
              topics: { management: { active: false } },
              visibility: { internal_topics: true },
              per_page: 40
            }
          }
        }
      end

      it "expect them in effect" do
        effective = described_class.effective

        refute(effective[:commanding][:active])
        refute(effective.dig(:ui, :topics, :management, :active))
        assert(effective.dig(:ui, :visibility, :internal_topics))
        assert_equal(40, effective.dig(:ui, :per_page))
      end
    end

    context "when the record stores false over a boot true" do
      before { config.ui.visibility.internal_topics = true }

      after { config.ui.visibility.internal_topics = false }

      let(:document) do
        { version: 1, settings: { ui: { visibility: { internal_topics: false } } } }
      end

      it "expect the stored false, because false is a value" do
        refute(described_class.effective.dig(:ui, :visibility, :internal_topics))
      end
    end

    context "when the boot config has commanding off and the record turns it on" do
      before { config.commanding.active = false }

      after { config.commanding.active = false }

      let(:document) { { version: 1, settings: { commanding: { active: true } } } }

      it "expect it to stay off" do
        refute(described_class.effective[:commanding][:active])
      end
    end

    context "when the boot config has topics management off and the record turns it on" do
      before { config.ui.topics.management.active = false }

      after { config.ui.topics.management.active = true }

      let(:document) { { version: 1, settings: { ui: { topics: { management: { active: true } } } } } }

      it "expect it to stay off" do
        refute(described_class.effective.dig(:ui, :topics, :management, :active))
      end
    end

    context "when the settings cannot be read" do
      let(:document) { false }

      it "expect all the changing and messages tools to be disabled" do
        refute(pause.available?)
        refute(delete.available?)
        refute(described_class.messages_active?)
      end

      it "expect the UI flags to fall back to the boot config" do
        assert_equal(config.ui.per_page, described_class.effective.dig(:ui, :per_page))
        assert_equal(
          config.ui.visibility.internal_topics,
          described_class.effective.dig(:ui, :visibility, :internal_topics)
        )
      end
    end
  end
end
