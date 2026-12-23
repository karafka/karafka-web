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
  let(:oss) { Karafka::Web::Ui::Lib::EffectiveConfig }

  it "expect to be prepended onto the OSS module when Pro is enabled" do
    assert_includes oss.singleton_class.ancestors, described_class
  end

  context "when the runtime settings are off" do
    before { config.ui.settings.active = false }

    it "expect the boot values and no topic read" do
      Karafka::Admin.expects(:read_topic).never

      assert_equal(config.ui.per_page, oss.per_page)
      assert_equal(config.ui.visibility.internal_topics, oss.internal_topics?)
    end
  end

  context "when the runtime settings are on" do
    before do
      config.ui.settings.active = true
      store.reset
    end

    after { store.reset }

    it "expect many reads to read the topic once" do
      Karafka::Admin.expects(:read_topic).returns([]).once

      2.times { oss.per_page }
    end

    context "when the record stores no UI settings" do
      before { store.stubs(:current).returns({ version: 1, settings: {} }) }

      it "expect the boot values" do
        assert_equal(config.ui.per_page, oss.per_page)
        assert_equal(config.ui.max_visible_payload_size, oss.max_visible_payload_size)
      end
    end

    context "when the record was never read and is unreadable" do
      before { store.stubs(:current).returns(false) }

      it "expect the boot values" do
        assert_equal(config.ui.per_page, oss.per_page)
      end
    end

    context "when the record stores UI settings" do
      before do
        store.stubs(:current).returns(
          {
            version: 1,
            settings: {
              ui: {
                visibility: { internal_topics: true, active_topics_cluster_lags_only: false },
                per_page: 40,
                lso_threshold: 0,
                max_visible_payload_size: 2048
              }
            }
          }
        )
      end

      it "expect the stored values to win over the boot ones" do
        assert(oss.internal_topics?)
        refute(oss.active_topics_cluster_lags_only?)
        assert_equal(40, oss.per_page)
        assert_equal(0, oss.lso_threshold)
        assert_equal(2048, oss.max_visible_payload_size)
      end
    end

    context "when the record stores false over a boot true" do
      before do
        config.ui.visibility.internal_topics = true
        store.stubs(:current).returns(
          { version: 1, settings: { ui: { visibility: { internal_topics: false } } } }
        )
      end

      after { config.ui.visibility.internal_topics = false }

      it "expect the stored false to win, because false is a value" do
        refute(oss.internal_topics?)
      end
    end
  end
end
