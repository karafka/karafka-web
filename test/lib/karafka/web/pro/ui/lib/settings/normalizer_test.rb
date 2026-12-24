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
  let(:params) { Karafka::Web::Ui::Controllers::Requests::Params.new(raw) }

  context "when all fields are given" do
    let(:raw) do
      {
        "version" => "3",
        "changing_tools" => { "karafka_pause_topic" => "on", "karafka_delete_topic" => "off" },
        "messages_active" => "on"
      }
    end

    it do
      assert_equal(
        {
          version: "3",
          changing_tools: { "karafka_pause_topic" => true, "karafka_delete_topic" => false },
          messages_active: true,
          commanding_active: nil,
          topics_management_active: nil,
          internal_topics: nil,
          active_topics_cluster_lags_only: nil,
          per_page: nil,
          lso_threshold: nil,
          max_visible_payload_size: nil
        },
        described_class.call(params)
      )
    end
  end

  context "when the Web UI fields are given" do
    let(:raw) do
      {
        "version" => "1",
        "commanding_active" => "off",
        "topics_management_active" => "on",
        "internal_topics" => "on",
        "active_topics_cluster_lags_only" => "off",
        "per_page" => "40",
        "lso_threshold" => "0",
        "max_visible_payload_size" => ""
      }
    end

    it "expect the selects and checkboxes to be typed and the numbers to stay Strings" do
      assert_equal(
        {
          version: "1",
          changing_tools: {},
          messages_active: nil,
          commanding_active: false,
          topics_management_active: true,
          internal_topics: true,
          active_topics_cluster_lags_only: false,
          per_page: "40",
          lso_threshold: "0",
          max_visible_payload_size: ""
        },
        described_class.call(params)
      )
    end
  end

  context "when a select posts a value that is neither on nor off" do
    let(:raw) { { "version" => "1", "internal_topics" => "maybe" } }

    it "expect it to stay as posted so the contract refuses it" do
      assert_equal("maybe", described_class.call(params)[:internal_topics])
    end
  end

  context "when a number field is not valid UTF-8" do
    let(:raw) { { "version" => "\xFF", "per_page" => "4\xFF" } }

    it "expect the invalid bytes to be replaced so the contract can refuse the value" do
      result = described_class.call(params)

      assert_equal("\uFFFD", result[:version])
      assert_equal("4\uFFFD", result[:per_page])
    end
  end

  context "when no field is given" do
    let(:raw) { {} }

    it do
      assert_equal(
        {
          version: "",
          changing_tools: {},
          messages_active: nil,
          commanding_active: nil,
          topics_management_active: nil,
          internal_topics: nil,
          active_topics_cluster_lags_only: nil,
          per_page: nil,
          lso_threshold: nil,
          max_visible_payload_size: nil
        },
        described_class.call(params)
      )
    end
  end

  context "when the form posts a tool list instead of the on/off fields" do
    let(:raw) { { "version" => "1", "changing_tools" => %w[karafka_pause_topic] } }

    it "expect the list to stay a list so the contract refuses it" do
      assert_equal(
        {
          version: "1",
          changing_tools: %w[karafka_pause_topic],
          messages_active: nil,
          commanding_active: nil,
          topics_management_active: nil,
          internal_topics: nil,
          active_topics_cluster_lags_only: nil,
          per_page: nil,
          lso_threshold: nil,
          max_visible_payload_size: nil
        },
        described_class.call(params)
      )
    end
  end

  context "when messages_active is off" do
    let(:raw) { { "version" => "1", "messages_active" => "off" } }

    it { assert_same(false, described_class.call(params)[:messages_active]) }
  end
end
