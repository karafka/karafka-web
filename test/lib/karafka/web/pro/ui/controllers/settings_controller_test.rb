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
  let(:app) { Karafka::Web::Pro::Ui::App }
  let(:config) { Karafka::Web.config }
  let(:store) { Karafka::Web::Pro::Settings::Store }
  let(:pause) { "karafka_pause_topic" }
  let(:delete) { "karafka_delete_topic" }
  let(:settings_topic) { create_topic }

  before do
    config.topics.settings.name = settings_topic
    config.ui.settings.active = true
    config.mcp.changing_tools = [pause, delete]
    config.mcp.messages.active = true
  end

  after do
    config.mcp.changing_tools = []
    config.mcp.messages.active = false
  end

  describe "#show" do
    context "when the runtime settings are off" do
      before do
        config.ui.settings.active = false
        get "settings"
      end

      it do
        refute(response.ok?)
        assert_equal(403, status)
      end
    end

    context "when the topic has no record" do
      before { get "settings" }

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("name=\"changing_tools[#{pause}]\" value=\"off\"")
        assert_body("name=\"changing_tools[#{delete}]\" value=\"off\"")
        assert_body("name=\"messages_active\" value=\"off\"")
        assert_body("Boot (hidden)")
        assert_body("Boot (active topics)")
        assert_body('placeholder="25"')
        assert_body("placeholder=\"#{config.ui.lso_threshold}\"")
        assert_body("placeholder=\"#{config.ui.max_visible_payload_size}\"")
        assert_body("Changes reach the Web UI and MCP processes within a minute.")
        assert_body("Consumer processes follow their boot configuration")
        assert_body("Save Settings")
        refute_body("Settings unavailable")
      end
    end

    context "when a tool is disabled in the settings" do
      before do
        store.save({ mcp: { disabled_changing_tools: [delete] } }, 0, {})
        get "settings"
      end

      it "expect the disabled tool unchecked and the kept one checked" do
        assert_ok
        pause_box = /type="checkbox"[^>]*name="changing_tools\[#{pause}\]"[^>]*checked/
        delete_box = /type="checkbox"[^>]*name="changing_tools\[#{delete}\]"[^>]*checked/

        assert_match(pause_box, body)
        refute_match(delete_box, body)
      end
    end

    context "when the settings cannot be read" do
      let(:settings_topic) { generate_topic_name }

      before { get "settings" }

      it do
        assert_ok
        assert_body("Settings unavailable")
        refute_body("Save Settings")
      end

      context "when this process read a valid record before" do
        before do
          store.stubs(:current).returns(false)
          store.stubs(:applied).returns(
            {
              version: 1,
              settings: { ui: { per_page: 40, visibility: { internal_topics: true } } }
            }
          )

          get "settings"
        end

        it "expect the last valid values shown in the disabled form" do
          assert_ok
          assert_body("Settings unavailable")
          assert_body('value="40"')
          assert_body('value="on" selected>Visible')
        end
      end
    end

    context "when the record uses the old enabled-tools shape" do
      before do
        produce(
          settings_topic,
          {
            schema_version: "1.0.0",
            version: 1,
            settings: { mcp: { changing_tools: [pause] } }
          }.to_json,
          key: "settings"
        )
        get "settings"
      end

      it "expect the settings to show as unavailable" do
        assert_ok
        assert_body("Settings unavailable")
        refute_body("Save Settings")
      end
    end

    context "when the record stores the UI flags" do
      before do
        store.save(
          {
            commanding: { active: false },
            ui: { visibility: { internal_topics: true }, per_page: 40 }
          },
          0,
          {}
        )
        get "settings"
      end

      it "expect the stored values in the fields" do
        assert_ok
        refute_match(/type="checkbox"[^>]*name="commanding_active"[^>]*checked/, body)
        assert_body('<option value="on" selected>Visible</option>')
        assert_body('value="40"')
      end
    end

    context "when the boot config has commanding and topics management off" do
      before do
        config.commanding.active = false
        config.ui.topics.management.active = false
        get "settings"
      end

      after do
        config.commanding.active = true
        config.ui.topics.management.active = true
      end

      it "expect the fields not to be offered" do
        assert_ok
        assert_body("Commanding is off in the boot configuration.")
        assert_body("Topics management is off in the boot configuration.")
        refute_body("name=\"commanding_active\"")
        refute_body("Consumer processes follow their boot configuration")
        refute_body("name=\"topics_management_active\"")
      end
    end
  end

  describe "#update" do
    let(:form) do
      {
        version: "0",
        changing_tools: { pause => "on", delete => "off" },
        messages_active: "on"
      }
    end

    context "when the change narrows the settings" do
      before { post "settings", form }

      it "expect the settings to be saved and narrowed" do
        assert_equal(302, response.status)
        assert_includes(flash[:success], "Settings successfully saved")

        document = store.current

        assert_equal(1, document[:version])
        assert_equal([delete], document[:settings][:mcp][:disabled_changing_tools])
        assert_same(true, document[:settings][:mcp][:messages][:active])
        assert(Karafka::Web::Pro::Mcp::Tools::PauseTopic.available?)
        refute(Karafka::Web::Pro::Mcp::Tools::DeleteTopic.available?)
      end
    end

    context "when the save changes nothing" do
      before do
        post "settings", form.merge(
          changing_tools: { pause => "on", delete => "on" }
        )
      end

      it "expect an empty disabled list and all the tools to stay on" do
        assert_equal(302, response.status)
        assert_equal([], store.current[:settings][:mcp][:disabled_changing_tools])
        assert(Karafka::Web::Pro::Mcp::Tools::PauseTopic.available?)
        assert(Karafka::Web::Pro::Mcp::Tools::DeleteTopic.available?)
      end
    end

    context "when the User-Agent is a binary non-ASCII string" do
      let(:trails_topic) { create_topic }

      before do
        config.topics.trails.name = trails_topic
        post "settings", form, { "HTTP_USER_AGENT" => "Zażółć/1.0".b }
      end

      it "expect the settings to be saved with the User-Agent as UTF-8 in the trail" do
        assert_equal(302, response.status)
        assert_includes(flash[:success], "Settings successfully saved")
        assert_equal("Zażółć/1.0", store.current[:actor][:user_agent])

        trail = JSON.parse(Karafka::Admin.read_topic(trails_topic, 0, 1).last.raw_payload)

        assert_equal("Zażółć/1.0", trail.dig("actor", "user_agent"))
      end
    end

    context "when the boot config has the messages tools off" do
      before do
        config.mcp.messages.active = false
        post "settings", { version: "0", changing_tools: { pause => "on", delete => "on" } }
        config.mcp.messages.active = true
      end

      it "expect them not to be overridden once the boot config turns them on" do
        assert_equal(302, response.status)
        assert_nil(store.current[:settings][:mcp][:messages])
        assert(Karafka::Web::Pro::Mcp::Tools::TopicMessages.available?)
      end
    end

    context "when the form names a tool the boot config does not enable" do
      before do
        config.mcp.changing_tools = [pause]
        post "settings", { version: "0", changing_tools: { pause => "on", delete => "on" } }
      end

      it "expect only boot tools to be offered and the boot ceiling to hold" do
        assert_equal(302, response.status)
        assert_equal([], store.current[:settings][:mcp][:disabled_changing_tools])
        refute(Karafka::Web::Pro::Mcp::Tools::DeleteTopic.available?)
      end
    end

    context "when the form turns on a disabled tool the boot config no longer enables" do
      before do
        store.save({ mcp: { disabled_changing_tools: [delete] } }, 0, {})
        config.mcp.changing_tools = [pause]
        post "settings", { version: "1", changing_tools: { pause => "on", delete => "on" } }
      end

      it "expect it to stay disabled" do
        assert_equal(302, response.status)
        assert_equal([delete], store.current[:settings][:mcp][:disabled_changing_tools])
        refute(Karafka::Web::Pro::Mcp::Tools::DeleteTopic.available?)
      end
    end

    context "when the boot config gained a tool after the last save" do
      before do
        store.save({ mcp: { disabled_changing_tools: [delete] } }, 0, {})
        config.mcp.changing_tools = [pause, delete, "karafka_resume_topic"]
      end

      it "expect it to be on without a new save" do
        assert(Karafka::Web::Pro::Mcp::Tools::ResumeTopic.available?)
      end

      it "expect the page to be able to turn it off" do
        post(
          "settings",
          version: "1",
          changing_tools: { pause => "on", delete => "off", "karafka_resume_topic" => "off" }
        )

        assert_equal(302, response.status)
        assert_equal(
          [delete, "karafka_resume_topic"],
          store.current[:settings][:mcp][:disabled_changing_tools]
        )
        refute(Karafka::Web::Pro::Mcp::Tools::ResumeTopic.available?)
      end
    end

    context "when the change enables again a tool disabled at runtime" do
      before do
        store.save({ mcp: { disabled_changing_tools: [pause], messages: { active: true } } }, 0, {})
        post "settings", { version: "1", changing_tools: { pause => "on", delete => "on" }, messages_active: "on" }
      end

      it "expect the default policy to refuse it" do
        assert_equal(403, status)
        assert_equal(1, store.current[:version])
      end
    end

    context "when the settings changed since the form was rendered" do
      before do
        store.save({ mcp: { disabled_changing_tools: [pause, delete], messages: { active: true } } }, 0, {})
        post "settings", form
      end

      it "expect the save to be refused" do
        assert_equal(302, response.status)
        assert_includes(flash[:error], "changed by someone else")
        assert_equal(1, store.current[:version])
      end
    end

    context "when a newer record disabled a tool the stale form turns on" do
      before do
        store.save({ mcp: { disabled_changing_tools: [pause] } }, 0, {})
        post "settings", { version: "0", changing_tools: { pause => "on", delete => "on" } }
      end

      it "expect the conflict flash, not the policy refusal" do
        assert_equal(302, response.status)
        assert_includes(flash[:error], "changed by someone else")
        assert_equal(1, store.current[:version])
      end
    end

    context "when the cached record is older than the one the form was rendered from" do
      before do
        store.current
        produce(
          settings_topic,
          {
            schema_version: Karafka::Web::Pro::Settings::Store::SCHEMA_VERSION,
            version: 1,
            settings: { mcp: { disabled_changing_tools: [pause] } }
          }.to_json,
          key: "settings"
        )
        post "settings", { version: "1", changing_tools: { pause => "on", delete => "on" } }
      end

      it "expect the newest record to decide and the widening to be refused" do
        assert_equal(403, status)
        assert_equal(1, store.current[:version])
      end
    end

    context "when the version is not a number" do
      before { post "settings", { version: "1abc", changing_tools: { pause => "on" } } }

      it do
        assert_ok
        assert_body("Please Correct the Following Errors Before Continuing")
      end
    end

    context "when the form names an unknown tool" do
      before { post "settings", { version: "0", changing_tools: { "karafka_unknown" => "on" } } }

      it do
        assert_ok
        assert_body("Please Correct the Following Errors Before Continuing")
      end
    end

    context "when the form posts a tool list instead of the on/off fields" do
      before { post "settings", { version: "0", changing_tools: [pause] } }

      it do
        assert_ok
        assert_body("Please Correct the Following Errors Before Continuing")
        assert_equal(0, store.current[:version])
      end
    end

    context "when the settings cannot be read" do
      let(:settings_topic) { generate_topic_name }

      before { post "settings", form }

      it { assert_equal(403, status) }
    end

    context "when the settings cannot be written" do
      before do
        Karafka::Web.producers.fully_acked.stubs(:produce_sync).raises(WaterDrop::Errors::ProduceError)
        post "settings", form
      end

      it do
        assert_equal(302, response.status)
        assert_includes(flash[:error], "Settings could not be saved")
      end
    end

    context "when the settings topic became unreadable during the save" do
      before do
        store.stubs(:save).raises(Karafka::Web::Errors::Settings::UnavailableError)
        post "settings", form
      end

      it do
        assert_equal(302, response.status)
        assert_includes(flash[:error], "Settings could not be saved")
      end
    end

    context "when the form turns commanding and topics management off" do
      before do
        post "settings", form.merge(commanding_active: "off", topics_management_active: "off")
      end

      it "expect the overrides stored and the features off" do
        assert_equal(302, response.status)

        settings = store.current[:settings]

        assert_same(false, settings.dig(:commanding, :active))
        assert_same(false, settings.dig(:ui, :topics, :management, :active))
        refute(Karafka::Web::Pro::Ui::Lib::Features.commanding?)
        refute(Karafka::Web::Pro::Ui::Lib::Features.topics_management?)
      end
    end

    context "when the form turns commanding back on" do
      before do
        store.save({ commanding: { active: false } }, 0, {})
        post "settings", form.merge(version: "1", commanding_active: "on")
      end

      it "expect the default policy to refuse it" do
        assert_equal(403, status)
        assert_equal(1, store.current[:version])
      end
    end

    context "when the boot config has commanding off and the form posts it" do
      before do
        config.commanding.active = false
        post "settings", form.merge(commanding_active: "off")
        config.commanding.active = true
      end

      it "expect the field not to have been offered and nothing stored" do
        assert_equal(302, response.status)
        assert_nil(store.current[:settings][:commanding])
      end
    end

    context "when the form posts the UI value fields" do
      before do
        post(
          "settings",
          form.merge(
            internal_topics: "on",
            active_topics_cluster_lags_only: "off",
            per_page: "40",
            lso_threshold: "0",
            max_visible_payload_size: "2048"
          )
        )
      end

      it "expect them stored typed" do
        assert_equal(302, response.status)

        settings = store.current[:settings]

        assert_same(true, settings.dig(:ui, :visibility, :internal_topics))
        assert_same(false, settings.dig(:ui, :visibility, :active_topics_cluster_lags_only))
        assert_equal(40, settings.dig(:ui, :per_page))
        assert_equal(0, settings.dig(:ui, :lso_threshold))
        assert_equal(2048, settings.dig(:ui, :max_visible_payload_size))
      end
    end

    context "when the form posts the empty select and number values" do
      before do
        store.save({ ui: { visibility: { internal_topics: true }, per_page: 40 } }, 0, {})
        post "settings", form.merge(version: "1", internal_topics: "", per_page: "")
      end

      it "expect the stored overrides removed" do
        assert_equal(302, response.status)
        assert_nil(store.current[:settings][:ui])
      end
    end

    context "when the version and the numbers are not valid UTF-8" do
      before do
        post(
          "settings",
          "version=%FF&per_page=%FF&lso_threshold=%FF&max_visible_payload_size=%FF"
        )
      end

      it "expect the save to be refused with an error" do
        assert_ok
        assert_body("Please Correct the Following Errors Before Continuing")
        assert_equal(0, store.current[:version])
      end
    end

    context "when per_page is not a number" do
      before do
        post(
          "settings",
          form.merge(
            per_page: "1abc",
            internal_topics: "on",
            active_topics_cluster_lags_only: "off",
            lso_threshold: "7",
            max_visible_payload_size: "9",
            messages_active: "off",
            commanding_active: "off",
            topics_management_active: "off"
          )
        )
      end

      it "expect the error and every posted value shown again" do
        assert_ok
        assert_body("Please Correct the Following Errors Before Continuing")
        assert_body('value="1abc"')
        assert_body('value="7"')
        assert_body('value="9"')
        assert_body('value="on" selected>Visible')
        assert_body('value="off" selected>All topics')

        pause_box = /type="checkbox"[^>]*name="changing_tools\[#{pause}\]"[^>]*checked/
        delete_box = /type="checkbox"[^>]*name="changing_tools\[#{delete}\]"[^>]*checked/
        messages_box = /type="checkbox"[^>]*name="messages_active"[^>]*checked/
        commanding_box = /type="checkbox"[^>]*name="commanding_active"[^>]*checked/
        topics_box = /type="checkbox"[^>]*name="topics_management_active"[^>]*checked/

        assert_match(pause_box, body)
        refute_match(delete_box, body)
        refute_match(messages_box, body)
        refute_match(commanding_box, body)
        refute_match(topics_box, body)
        assert_equal(0, store.current[:version])
      end
    end
  end
end
