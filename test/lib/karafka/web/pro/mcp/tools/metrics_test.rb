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

  context "when range is not provided" do
    it do
      refute(result[:isError])
      assert_equal("seconds", structured[:range])
      refute_empty(structured[:aggregated])
      assert_kind_of(Array, structured[:topics])
    end

    it "summarizes each topic without its samples" do
      refute_empty(structured[:topics])

      structured[:topics].each do |topic|
        assert_equal(%i[first last max min], topic[:lag].keys.sort)
        refute(topic.key?(:samples))
      end
    end
  end

  context "when topics have different lags" do
    let(:metrics_topic) { create_topic }

    before do
      metrics = Fixtures.consumers_metrics_json
      metrics[:consumer_groups][:seconds].last.last[:example_app6_app][:visits][:lag_hybrid] = 5
      Karafka::Web.config.topics.consumers.metrics.name = metrics_topic
      produce(metrics_topic, metrics.to_json)
    end

    it "lists the highest lag first" do
      assert_equal(%w[visits default], structured[:topics].first(2).map { |row| row[:topic_name] })
      assert_equal([5, 1, 0], structured[:topics].map { |row| row[:lag][:last] })
    end
  end

  context "when asking for one topic" do
    let(:listed) { described_class.new({}).call.dig(:structuredContent, :topics).first }
    let(:arguments) do
      { "topic_name" => listed[:topic_name], "consumer_group_id" => listed[:consumer_group_id] }
    end

    it "returns its samples, which match the summary" do
      assert_equal(1, structured[:topics].size)

      topic = structured[:topics].first
      lags = topic[:samples].filter_map { |_time, metrics| metrics[:lag_hybrid] }

      assert_equal({ first: lags.first, last: lags.last, min: lags.min, max: lags.max }, topic[:lag])
    end
  end

  context "when range is provided" do
    let(:arguments) { { "range" => "days" } }

    it { assert_equal("days", structured[:range]) }
  end

  context "when range is not allowed" do
    let(:arguments) { { "range" => "weeks" } }

    it { assert_raises(Karafka::Web::Errors::Mcp::InvalidArgumentsError) { result } }
  end

  context "when metrics are missing" do
    before { Karafka::Web.config.topics.consumers.metrics.name = create_topic }

    it { assert(result[:isError]) }
  end
end
