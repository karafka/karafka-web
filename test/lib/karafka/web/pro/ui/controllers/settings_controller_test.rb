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
        assert_body("value=\"#{pause}\"")
        assert_body("value=\"#{delete}\"")
        assert_body("Save Settings")
        refute_body("Settings unavailable")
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
    end
  end

  describe "#update" do
    let(:form) { { version: "0", changing_tools: [pause] } }

    context "when the change narrows the settings" do
      before { post "settings", form }

      it "expect the settings to be saved and narrowed" do
        assert_equal(302, response.status)
        assert_includes(flash[:success], "Settings successfully saved")

        document = store.current

        assert_equal(1, document[:version])
        assert_equal([pause], document[:settings][:mcp][:changing_tools])
        assert_same(false, document[:settings][:mcp][:messages][:active])
        refute(Karafka::Web::Pro::Mcp::Tools::DeleteTopic.available?)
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
        post "settings", { version: "0", changing_tools: [pause, delete] }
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
        post "settings", { version: "0", changing_tools: [pause, delete], messages_active: "true" }
      end

      it "expect only boot tools to be saved" do
        assert_equal(302, response.status)
        assert_equal([pause], store.current[:settings][:mcp][:changing_tools])
      end
    end

    context "when the change enables again a tool disabled at runtime" do
      before do
        store.save({ mcp: { changing_tools: [pause], messages: { active: true } } }, 0, {})
        post "settings", { version: "1", changing_tools: [pause, delete], messages_active: "true" }
      end

      it "expect the default policy to refuse it" do
        assert_equal(403, status)
        assert_equal(1, store.current[:version])
      end
    end

    context "when the settings changed since the form was rendered" do
      before do
        store.save({ mcp: { changing_tools: [pause, delete], messages: { active: true } } }, 0, {})
        post "settings", form
      end

      it "expect the save to be refused" do
        assert_equal(302, response.status)
        assert_includes(flash[:error], "changed by someone else")
        assert_equal(1, store.current[:version])
      end
    end

    context "when the version is not a number" do
      before { post "settings", { version: "1abc", changing_tools: [pause] } }

      it do
        assert_ok
        assert_body("Please Correct the Following Errors Before Continuing")
      end
    end

    context "when the form names an unknown tool" do
      before { post "settings", { version: "0", changing_tools: ["karafka_unknown"] } }

      it do
        assert_ok
        assert_body("Please Correct the Following Errors Before Continuing")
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
  end
end
