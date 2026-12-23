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
    config.commanding.active = true
    config.ui.topics.management.active = true
  end

  after do
    config.mcp.changing_tools = []
    config.mcp.messages.active = false
    config.commanding.active = false
    config.ui.topics.management.active = true
  end

  def form(tools, messages_active = nil, extra = {})
    { version: "1", changing_tools: tools, messages_active: messages_active }.merge(extra)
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

    context "when a false override is stored" do
      let(:stored) { { mcp: { messages: { active: false } } } }

      it "expect the stored false to stay when the form turns them on" do
        assert_same(false, call(form({}, true)).dig(:mcp, :messages, :active))
      end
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

  context "when the form turns commanding off" do
    it "expect the override to be stored" do
      assert_same(false, call(form({}, nil, commanding_active: false)).dig(:commanding, :active))
    end
  end

  context "when the form turns commanding back on" do
    let(:stored) { { commanding: { active: false } } }

    it "expect the override to be removed" do
      assert_nil(call(form({}, nil, commanding_active: true))[:commanding])
    end
  end

  context "when the form does not offer commanding" do
    let(:stored) { { commanding: { active: false } } }

    it "expect the stored override to stay" do
      assert_same(false, call(form({}, nil))[:commanding][:active])
    end
  end

  context "when the boot config has commanding off" do
    before { config.commanding.active = false }

    it "expect the offered value to be ignored" do
      assert_nil(call(form({}, nil, commanding_active: false))[:commanding])
    end

    context "when a false override is stored" do
      let(:stored) { { commanding: { active: false } } }

      it "expect the stored false to stay when the form turns it on" do
        assert_same(false, call(form({}, nil, commanding_active: true))[:commanding][:active])
      end
    end
  end

  context "when the boot config has topics management off" do
    before { config.ui.topics.management.active = false }

    it "expect the offered value to be ignored" do
      assert_nil(call(form({}, nil, topics_management_active: false))[:ui])
    end

    context "when a false override is stored" do
      let(:stored) { { ui: { topics: { management: { active: false } } } } }

      it "expect the stored false to stay when the form turns it on" do
        settings = call(form({}, nil, topics_management_active: true))

        assert_same(false, settings.dig(:ui, :topics, :management, :active))
      end
    end
  end

  context "when the form turns topics management off" do
    it "expect the override to be stored" do
      settings = call(form({}, nil, topics_management_active: false))

      assert_same(false, settings.dig(:ui, :topics, :management, :active))
    end
  end

  context "when the form turns topics management back on" do
    let(:stored) { { ui: { topics: { management: { active: false } } } } }

    it "expect the empty levels to be removed with the override" do
      assert_nil(call(form({}, nil, topics_management_active: true))[:ui])
    end
  end

  context "when the form posts the internal topics select" do
    it "expect on and off to store booleans" do
      assert_same(
        true,
        call(form({}, nil, internal_topics: true)).dig(:ui, :visibility, :internal_topics)
      )
      assert_same(
        false,
        call(form({}, nil, internal_topics: false)).dig(:ui, :visibility, :internal_topics)
      )
    end

    it "expect the empty value to remove the stored override" do
      settings = call(form({}, nil, internal_topics: ""))

      assert_nil(settings[:ui])
    end

    context "when an override is stored" do
      let(:stored) { { ui: { visibility: { internal_topics: true } } } }

      it "expect no offered value to keep the stored one" do
        assert_same(true, call(form({}, nil)).dig(:ui, :visibility, :internal_topics))
      end
    end
  end

  context "when the form posts the cluster lags select" do
    it "expect on and off to store booleans" do
      assert_same(
        true,
        call(form({}, nil, active_topics_cluster_lags_only: true))
          .dig(:ui, :visibility, :active_topics_cluster_lags_only)
      )
      assert_same(
        false,
        call(form({}, nil, active_topics_cluster_lags_only: false))
          .dig(:ui, :visibility, :active_topics_cluster_lags_only)
      )
    end

    it "expect the empty value to remove the stored override" do
      settings = call(form({}, nil, active_topics_cluster_lags_only: ""))

      assert_nil(settings[:ui])
    end

    context "when an override is stored" do
      let(:stored) { { ui: { visibility: { active_topics_cluster_lags_only: false } } } }

      it "expect no offered value to keep the stored one" do
        assert_same(
          false,
          call(form({}, nil)).dig(:ui, :visibility, :active_topics_cluster_lags_only)
        )
      end
    end
  end

  context "when the form posts the number fields" do
    it "expect them to be stored as integers" do
      settings = call(
        form(
          {},
          nil,
          per_page: "40",
          lso_threshold: "0",
          max_visible_payload_size: "2048"
        )
      )

      assert_equal(40, settings.dig(:ui, :per_page))
      assert_equal(0, settings.dig(:ui, :lso_threshold))
      assert_equal(2048, settings.dig(:ui, :max_visible_payload_size))
    end

    it "expect the empty values to remove the stored ones" do
      settings = call(form({}, nil, per_page: "", lso_threshold: "", max_visible_payload_size: ""))

      assert_nil(settings[:ui])
    end

    context "when numbers are stored" do
      let(:stored) { { ui: { per_page: 10, lso_threshold: 5, max_visible_payload_size: 9 } } }

      it "expect no offered value to keep the stored ones" do
        settings = call(form({}, nil))

        assert_equal(10, settings.dig(:ui, :per_page))
        assert_equal(5, settings.dig(:ui, :lso_threshold))
        assert_equal(9, settings.dig(:ui, :max_visible_payload_size))
      end
    end
  end

  it "expect the stored settings not to be mutated" do
    stored_settings = { mcp: { disabled_changing_tools: [delete] } }
    described_class.call(stored_settings, form(pause => false), config)

    assert_equal({ mcp: { disabled_changing_tools: [delete] } }, stored_settings)
  end

  it "expect the stored UI settings not to be mutated" do
    stored_settings = { ui: { visibility: { internal_topics: true }, per_page: 10 } }
    described_class.call(
      stored_settings,
      form({}, nil, internal_topics: false, per_page: "20"),
      config
    )

    assert_equal(
      { ui: { visibility: { internal_topics: true }, per_page: 10 } },
      stored_settings
    )
  end
end
