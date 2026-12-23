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
  let(:result) { described_class.new(arguments).call }
  let(:arguments) { {} }
  let(:structured) { result.fetch(:structuredContent) }

  context "when there is state" do
    let(:rows) { structured.fetch(:topics) }
    let(:lagging) { rows.first }

    it "returns a row per consumer group topic, the worst lag first" do
      refute(result[:isError])
      assert_equal(3, structured[:total_count])
      refute(structured[:truncated])
      assert_equal(%w[default test2 visits], rows.map { |row| row[:topic_name] }.sort)
      assert_equal(rows.map { |row| row[:total_lag] }.sort.reverse, rows.map { |row| row[:total_lag] })
      assert_equal(JSON.parse(structured.to_json), JSON.parse(result.dig(:content, 0, :text)))
    end

    it "maps the aggregated topic health" do
      assert_equal("example_app6_app", lagging[:consumer_group_id])
      assert_equal("default", lagging[:topic_name])
      assert_in_delta(2_690_818_656.575513, lagging[:rebalanced_at])
      assert_equal(1, lagging[:partition_count])
      assert_equal(213_731_273, lagging[:total_lag])
      assert_equal(-3, lagging[:lag_change])
      assert_equal(213_731_273, lagging[:max_lag])
      assert_equal(0, lagging[:max_lag_partition])
      assert_equal(:active, lagging[:lso_risk_state])
      assert_equal(0, lagging[:paused_partitions])
    end

    it "marks topics without lag data" do
      row = rows.find { |details| details[:topic_name] == "test2" }

      assert_equal(-1, row[:total_lag])
      assert_equal(-1, row[:max_lag_partition])
    end

    context "when the runtime settings lower the LSO threshold to zero" do
      before do
        Karafka::Web.config.ui.settings.active = true
        Karafka::Web::Pro::Settings::Store.stubs(:current).returns(
          { version: 1, settings: { ui: { lso_threshold: 0 } } }
        )
      end

      it "expect it to apply instead of the boot value" do
        assert_equal(:stopped, lagging[:lso_risk_state])
      end
    end

    context "when there are more topics than the limit" do
      let(:arguments) { { "limit" => 1 } }

      it "returns the worst one and says that there are more" do
        assert_equal(%w[default], rows.map { |row| row[:topic_name] })
        assert_equal(3, structured[:total_count])
        assert(structured[:truncated])
      end
    end

    context "when filtering by the topic" do
      let(:arguments) { { "topic_name" => "visits" } }

      it { assert_equal(%w[visits], rows.map { |row| row[:topic_name] }) }
    end

    context "when filtering by another consumer group" do
      let(:arguments) { { "consumer_group_id" => "other" } }

      it { assert_empty(rows) }
    end
  end

  context "when the limit is out of range" do
    [0, 201, "5"].each do |limit|
      context "when it is #{limit.inspect}" do
        let(:arguments) { { "limit" => limit } }

        it do
          error = assert_raises(Karafka::Web::Errors::Mcp::InvalidArgumentsError) { result }

          assert_equal("limit must be an integer from 1 to 200", error.message)
        end
      end
    end
  end

  context "when state is missing" do
    before { Karafka::Web.config.topics.consumers.states.name = create_topic }

    it "returns a tool error" do
      assert(result[:isError])
      assert_includes(result.dig(:content, 0, :text), "karafka_status")
    end
  end

  context "when an unknown argument is given" do
    let(:arguments) { { "topic" => "test" } }

    it { assert_raises(Karafka::Web::Errors::Mcp::InvalidArgumentsError) { result } }
  end
end
