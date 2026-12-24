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
  let(:arguments) { { "consumer_group_id" => group_id, "topic_name" => topic_name } }
  let(:structured) { result.fetch(:structuredContent) }
  let(:partitions) { structured.fetch(:partitions) }
  let(:group_id) { "it-partitions-#{SecureRandom.uuid}" }

  context "when no process consumes the topic" do
    let(:topic_name) { create_topic(partitions: 3) }

    before do
      produce_many(topic_name, Array.new(10, &:to_s), partition: 0)
      produce_many(topic_name, Array.new(20, &:to_s), partition: 1)
      Karafka::Admin.seek_consumer_group(group_id, topic_name => { 0 => 4, 1 => 5 })
    end

    it "returns the offsets and lags from Kafka, the worst lag first" do
      refute(result[:isError])
      assert_equal([1, 0, 2], partitions.map { |row| row[:partition] })
      assert_equal([15, 6, -1], partitions.map { |row| row[:lag] })
      assert_equal([5, 4, -1], partitions.map { |row| row[:committed_offset] })
      assert_equal([0, 0, 0], partitions.map { |row| row[:never_committed_messages] })
      assert(partitions.all? { |row| row[:consumer].nil? })
    end

    context "when a partition without a committed offset has messages" do
      before { produce_many(topic_name, Array.new(30, &:to_s), partition: 2) }

      it "tells how many and puts it before the smaller lags" do
        assert_equal([2, 1, 0], partitions.map { |row| row[:partition] })
        assert_equal([-1, 15, 6], partitions.map { |row| row[:lag] })
        assert_equal([30, 0, 0], partitions.map { |row| row[:never_committed_messages] })
      end

      context "when Kafka already deleted some of them" do
        before { Karafka::Admin.delete_records(topic_name => [{ partition: 2, offset: 20 }]) }

        it "counts only those it still has" do
          assert_equal([1, 2, 0], partitions.map { |row| row[:partition] })
          assert_equal([0, 10, 0], partitions.map { |row| row[:never_committed_messages] })
        end
      end
    end

    context "when consumers never reported their state" do
      before { Karafka::Web.config.topics.consumers.states.name = create_topic }

      it { assert_equal(3, partitions.size) }
    end

    context "when there are more partitions than the limit" do
      let(:arguments) { { "consumer_group_id" => group_id, "topic_name" => topic_name, "limit" => 1 } }

      it do
        assert_equal([1], partitions.map { |row| row[:partition] })
        assert_equal(3, structured[:total_count])
        assert(structured[:truncated])
      end
    end
  end

  context "when a running process reports the partition" do
    let(:group_id) { "example_app6_app" }
    let(:topic_name) { "default" }

    it "returns what the process reports" do
      consumer = partitions.find { |row| row[:partition].zero? }.fetch(:consumer)

      assert_equal("shinra:1:1", consumer[:process_id])
      assert_equal(213_731_273, consumer[:lag])
      assert_equal("active", consumer[:poll_state])
      assert_equal(:active, consumer[:lso_risk_state])
      assert_equal(327_355, consumer[:stored_offset])
    end

    context "when it reports many partitions" do
      let(:reports_topic) { create_topic }

      before do
        Karafka::Web.config.topics.consumers.reports.name = reports_topic

        report = Fixtures.consumers_reports_json(symbolize_names: false)
        reported = report.dig(
          "consumer_groups", "example_app6_app", "subscription_groups", "c4ca4238a0b9_0",
          "topics", "default", "partitions"
        )
        base = reported["0"]

        3.times { |id| reported[id.to_s] = base.merge("id" => id) }

        produce(reports_topic, report.to_json, key: report["process"]["id"])

        Karafka::Web::Ui::Lib::EffectiveConfig.expects(:lso_threshold).returns(1).once
      end

      it "judges all of them with one read of the LSO threshold" do
        states = partitions.filter_map { |row| row[:consumer] }.map { |details| details[:lso_risk_state] }

        assert_equal(%i[stopped stopped stopped], states)
      end
    end
  end

  context "when the group never committed on the topic" do
    let(:topic_name) { create_topic }

    before { produce(topic_name, "1") }

    context "when nothing knows the group" do
      it "says that it does not exist" do
        assert(result[:isError])
        assert_includes(
          result.dig(:content, 0, :text),
          "Consumer group #{group_id} does not exist. Call karafka_routing"
        )
      end
    end

    context "when the group is in the routing, but did not start yet" do
      before do
        group = group_id
        topic = topic_name

        draw_routes do
          consumer_group(group) do
            topic(topic) { consumer Karafka::BaseConsumer }
          end
        end
      end

      it "returns the partitions without offsets" do
        refute(result[:isError])
        assert_equal([-1], partitions.map { |row| row[:committed_offset] })
      end
    end

    context "when Kafka knows the group from another topic" do
      before { Karafka::Admin.seek_consumer_group(group_id, create_topic => { 0 => 0 }) }

      it { refute(result[:isError]) }
    end
  end

  context "when the topic does not exist" do
    let(:topic_name) { generate_topic_name }

    it do
      assert(result[:isError])
      assert_includes(result.dig(:content, 0, :text), "karafka_health")
    end
  end

  context "when the topic is missing in the arguments" do
    let(:arguments) { { "consumer_group_id" => group_id } }

    it { assert_raises(Karafka::Web::Errors::Mcp::InvalidArgumentsError) { result } }
  end
end
