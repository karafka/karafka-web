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
  let(:pause) { "karafka_pause_topic" }
  let(:resume) { "karafka_resume_topic" }
  let(:delete) { "karafka_delete_topic" }
  let(:stored) { {} }

  before do
    config.mcp.changing_tools = [pause, resume, delete]
    config.mcp.messages.active = true
  end

  after do
    config.mcp.changing_tools = []
    config.mcp.messages.active = false
  end

  def form(tools, messages_active = nil)
    { version: "1", changing_tools: tools, messages_active: messages_active }
  end

  def call(form)
    described_class.call(stored, form, config)
  end

  def disabled(tools)
    call(form(tools)).dig(:mcp, :disabled_changing_tools)
  end

  it "expect the offered tools that are off to become the disabled list" do
    assert_equal(
      [delete],
      disabled(pause => true, resume => true, delete => false)
    )
  end

  it "expect an empty disabled list when everything the form offers is on" do
    assert_equal([], disabled(pause => true, resume => true, delete => true))
  end

  it "expect nothing to change when the form offers nothing" do
    assert_equal([], disabled({}))
  end

  context "when one tool is already disabled" do
    let(:stored) { { mcp: { disabled_changing_tools: [delete] } } }

    it "expect turning it back on to remove it from the list" do
      assert_equal([], disabled(delete => true))
    end

    it "expect a tool the form does not offer to keep its state" do
      assert_equal([delete], disabled(pause => true))
    end
  end

  context "when a disabled tool is not in the boot config" do
    let(:stored) { { mcp: { disabled_changing_tools: [delete] } } }

    before { config.mcp.changing_tools = [pause] }

    it "expect a save to not remove it from the list" do
      assert_equal([delete], disabled(pause => true, delete => true))
    end
  end

  context "when the boot config lost a tool, a save happened and it gained it back" do
    before { config.mcp.changing_tools = [pause] }

    context "when the tool was never disabled" do
      it "expect it to be on" do
        assert_equal([], disabled(pause => true))
      end
    end

    context "when the tool was disabled" do
      let(:stored) { { mcp: { disabled_changing_tools: [delete] } } }

      it "expect it to stay disabled" do
        assert_equal([delete], disabled(pause => true))
      end
    end
  end

  context "when the form was rendered before the boot config gained a tool" do
    it "expect the tool the form did not show to stay on" do
      assert_equal([delete], disabled(pause => true, delete => false))
      refute_includes(disabled(pause => true, delete => true), resume)
    end
  end

  context "when the form does not offer the messages tools" do
    it "expect no messages override to be stored" do
      assert_nil(call(form({}, nil)).dig(:mcp, :messages))
    end
  end

  context "when the boot config has the messages tools off" do
    before { config.mcp.messages.active = false }

    it "expect the offered value to be ignored" do
      assert_nil(call(form({}, true)).dig(:mcp, :messages))
    end
  end

  context "when the boot config has the messages tools on" do
    it "expect an offered off to store the override" do
      assert_same(false, call(form({}, false)).dig(:mcp, :messages, :active))
    end

    it "expect an offered on to store the override" do
      assert_same(true, call(form({}, true)).dig(:mcp, :messages, :active))
    end

    context "when the messages tools are already disabled" do
      let(:stored) { { mcp: { messages: { active: false } } } }

      it "expect no offered value to keep the stored one" do
        assert_same(false, call(form({}, nil)).dig(:mcp, :messages, :active))
      end
    end
  end

  context "when the stored settings hold other namespaces" do
    let(:stored) { { ui: { per_page: 10 }, mcp: { disabled_changing_tools: [delete] } } }

    it "expect them to be copied" do
      settings = call(form(pause => true))

      assert_equal({ per_page: 10 }, settings[:ui])
      assert_equal([delete], settings.dig(:mcp, :disabled_changing_tools))
    end
  end

  it "expect the stored settings not to be mutated" do
    stored_settings = { mcp: { disabled_changing_tools: [delete] } }
    described_class.call(stored_settings, form(pause => false), config)

    assert_equal({ mcp: { disabled_changing_tools: [delete] } }, stored_settings)
  end
end
