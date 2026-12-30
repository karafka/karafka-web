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
  let(:runner) { described_class.new(topic, partitions_count, search_criteria) }

  context "when using mocked specs" do
    let(:topic) { "test_topic" }
    let(:partitions_count) { 3 }
    let(:search_criteria) do
      {
        matcher: Karafka::Web::Pro::Ui::Lib::Explorer::Search::Matchers::RawPayloadIncludes.name,
        limit: 10,
        offset: 0,
        offset_type: "latest",
        partitions: %w[0 1],
        phrase: "test phrase",
        timestamp: (Time.now.to_f * 1_000).to_i
      }
    end

    let(:matcher_instance) { stub(call: false) }
    let(:iterator_instance) { stub }

    4.times do |i|
      let(:"message#{i + 1}") do
        stub(partition: i % 2,
          offset: i,
          timestamp: Time.now - 10,
          clean!: nil,
          raw_payload: "",
          raw_headers: {})
      end
    end

    before do
      Karafka::Web::Pro::Ui::Lib::Explorer::Search::Matchers::RawPayloadIncludes.stubs(:new).returns(matcher_instance)

      Karafka::Pro::Iterator.stubs(:new).returns(iterator_instance)

      iterator_instance.stubs(:each).multiple_yields([message1], [message2], [message3], [message4])

      iterator_instance.stubs(:stop)

      iterator_instance.stubs(:stop_current_partition)
    end

    describe "the latest start offset" do
      let(:starts) do
        query = nil
        Karafka::Pro::Iterator
          .stubs(:new)
          .with { |q| (query = q).is_a?(Hash) }
          .returns(iterator_instance)
        runner.call
        query.fetch(topic).values
      end

      context "when there are fewer partitions than the limit" do
        it { assert_equal([-5, -5], starts) }
      end

      context "when there are more partitions than the limit" do
        let(:partitions_count) { 20 }

        before do
          search_criteria[:limit] = 5
          search_criteria[:partitions] = %w[all]
        end

        it "still looks back rather than collapsing to the oldest message" do
          assert_equal(20, starts.size)
          assert(starts.all?(&:negative?), "expected negative look-backs, got #{starts.uniq}")
        end

        it "clamps to one message per partition" do
          assert_equal([-1], starts.uniq)
        end
      end
    end

    describe "the end of the search from a timestamp" do
      let(:topic) { create_topic(partitions: 2) }
      let(:partitions_count) { 2 }

      # Iterator gives offsets 0 and 2 of the partition 0 and offsets 1 and 3 of the partition 1, so
      # only the first one is from before the search
      before do
        search_criteria[:offset_type] = "timestamp"

        produce_many(topic, %w[1 2], partition: 0)
        produce(topic, "1", partition: 1)
      end

      it "expect not to check messages written after the search started" do
        iterator_instance.expects(:stop_current_partition).times(3)

        _results, metrics = runner.call

        assert_equal(1, metrics[:totals][:checked])
        assert_equal(0, metrics[:partitions][0][:last_message].offset)
      end
    end

    describe "#call" do
      it "returns the matched results and metrics" do
        results, metrics = runner.call

        assert_kind_of(Array, results)
        assert_kind_of(Hash, metrics)
        assert_kind_of(Hash, metrics[:totals])
        assert_kind_of(Hash, metrics[:partitions])
      end

      it "collects the correct metrics" do
        _results, metrics = runner.call

        assert_equal(4, metrics[:totals][:checked])
        assert_equal(0, metrics[:totals][:matched])
      end

      context "when a message matches the phrase" do
        before do
          matcher_instance.stubs(:call).returns(true)
        end

        it "adds the message to the matched results" do
          results, = runner.call

          assert_equal(4, results.size)
        end
      end

      context "when the total checked limit reach the limit" do
        let(:search_criteria) do
          {
            matcher: Karafka::Web::Pro::Ui::Lib::Explorer::Search::Matchers::RawPayloadIncludes.name,
            limit: 1,
            offset: 0,
            offset_type: "latest",
            partitions: %w[0 1],
            phrase: "test phrase",
            timestamp: (Time.now.to_f * 1_000).to_i
          }
        end

        before { iterator_instance.stubs(:stop) }

        it "stops the iterator" do
          iterator_instance.expects(:stop).at_least_once
          runner.call
        end
      end

      context "when the checked limit for a partition reach the limit" do
        let(:search_criteria) do
          {
            matcher: Karafka::Web::Pro::Ui::Lib::Explorer::Search::Matchers::RawPayloadIncludes.name,
            limit: 3,
            offset: 0,
            offset_type: "latest",
            partitions: %w[0 1],
            phrase: "test phrase",
            timestamp: (Time.now.to_f * 1_000).to_i
          }
        end

        before { iterator_instance.stubs(:stop_current_partition) }

        it "stops the current partition in the iterator" do
          iterator_instance.expects(:stop_current_partition).at_least_once
          runner.call
        end
      end
    end
  end

  # Search is also covered with controller specs
  context "when runningend to end search integrations" do
    let(:partitions_count) { 1 }

    let(:search_criteria) do
      {
        matcher: Karafka::Web::Pro::Ui::Lib::Explorer::Search::Matchers::RawPayloadIncludes.name,
        limit: 100,
        offset: 0,
        offset_type: "latest",
        partitions: %w[0 1],
        phrase: "test phrase",
        timestamp: Time.now.to_i
      }
    end

    context "when requested topic does not exist" do
      let(:topic) { generate_topic_name }

      it { assert_raises(Rdkafka::RdkafkaError) { runner.call } }
    end

    context "when topic exists but we want to search in a higher partition" do
      let(:topic) { create_topic }
      let(:partitions_count) { 1 }

      it { assert_equal([], runner.call.first) }
    end

    context "when none of the requested partitions exist" do
      let(:topic) { create_topic }
      let(:partitions_count) { 1 }

      before do
        # Partition 0 holds a match, so falling back to it would return a result the operator
        # never asked for
        produce(topic, "12 test phrase 12", partition: 0)

        search_criteria[:partitions] = %w[999]
      end

      it "returns nothing instead of searching partition 0" do
        results, details = runner.call

        assert_equal([], results)
        assert_equal(0, details[:totals][:checked])
        assert_equal(0, details[:totals][:matched])
        assert_empty(details[:partitions])
        assert_equal(:eof, details[:stop_reason])
      end

      context "when searching from an offset" do
        before { search_criteria[:offset_type] = "offset" }

        it { assert_equal([], runner.call.first) }
      end
    end

    context "when we want to search in many partitions and all include some data" do
      let(:topic) { create_topic(partitions: 2) }
      let(:partitions_count) { 2 }

      before do
        produce(topic, "12 test phrase 12", partition: 0)
        produce(topic, "12 test phrase 12", partition: 1)
        produce(topic, "na", partition: 0)
        produce(topic, "na", partition: 1)
      end

      it { assert_equal(2, runner.call.first.size) }
    end

    context "when we want to search in one partition and others have data" do
      let(:topic) { create_topic(partitions: 2) }
      let(:partitions_count) { 2 }

      before do
        produce(topic, "12 test phrase 12", partition: 1)
        produce(topic, "na", partition: 0)
        produce(topic, "na", partition: 1)

        search_criteria[:partitions][0]
      end

      it { assert_equal(1, runner.call.first.size) }
    end

    context "when we want to search from beginning but what we want is ahead of our limits" do
      let(:topic) { create_topic }

      before do
        20.times { produce(topic, "na") }

        produce(topic, "12 test phrase 12", partition: 0)

        search_criteria[:limit] = 10
        search_criteria[:offset_type] = "offset"
        search_criteria[:offset] = 0
      end

      it { assert_equal(0, runner.call.first.size) }
    end

    context "when we want to search from beginning on many and divided does not reach" do
      let(:topic) { create_topic(partitions: 10) }
      let(:partitions_count) { 10 }

      before do
        10.times do |partition|
          12.times { produce(topic, "na", partition: partition) }
          produce(topic, "12 test phrase 12", partition: partition)
        end

        search_criteria[:limit] = 100
        search_criteria[:offset_type] = "offset"
        search_criteria[:offset] = 0
        search_criteria[:partitions] = %w[all]
      end

      it { assert_equal(0, runner.call.first.size) }
    end

    context "when we want to search from beginning on many and divided reaches" do
      let(:topic) { create_topic(partitions: 10) }
      let(:partitions_count) { 10 }

      before do
        10.times do |partition|
          produce(topic, "12 test phrase 12", partition: partition)
        end

        search_criteria[:limit] = 100
        search_criteria[:offset_type] = "offset"
        search_criteria[:offset] = 0
        search_criteria[:partitions] = %w[all]
      end

      it { assert_equal(10, runner.call.first.size) }
    end

    context "when searching from an offset that not all the partitions have" do
      let(:topic) { create_topic(partitions: 3) }
      let(:partitions_count) { 3 }
      let(:found) { runner.call.first.map { |message| [message.partition, message.offset] }.sort }
      let(:details) { runner.call.last }

      before do
        produce_many(topic, Array.new(6, "12 test phrase 12"), partition: 0)
        produce_many(topic, Array.new(2, "12 test phrase 12"), partition: 1)
        produce_many(topic, Array.new(3, "12 test phrase 12"), partition: 2)

        search_criteria[:limit] = 3
        search_criteria[:offset_type] = "offset"
        search_criteria[:offset] = 3
        search_criteria[:partitions] = %w[all]
      end

      it "expect to search only in those that have it, with the whole limit" do
        assert_equal([[0, 3], [0, 4], [0, 5]], found)
      end

      it { assert_equal([0], details[:partitions].keys) }

      context "when it is the last offset of a partition" do
        before { search_criteria[:offset] = 2 }

        it { assert_equal([[0, 2], [2, 2]], found) }
      end

      context "when none of the partitions have it" do
        before { search_criteria[:offset] = 6 }

        it "expect to check nothing" do
          assert_equal([], found)
        end

        it "expect to report an empty search" do
          assert_equal(0, details[:totals][:checked])
          assert_empty(details[:partitions])
          assert_equal(:eof, details[:stop_reason])
        end
      end

      context "when the requested offset was already removed" do
        before do
          Karafka::Admin.delete_records(topic => [{ partition: 0, offset: 4 }])
          search_criteria[:partitions] = %w[0]
        end

        it { assert_equal([[0, 4], [0, 5]], found) }
      end
    end

    context "when searching from a timestamp with an offset that not all the partitions have" do
      let(:topic) { create_topic(partitions: 2) }
      let(:partitions_count) { 2 }

      before do
        produce_many(topic, Array.new(4, "12 test phrase 12"), partition: 0)
        produce_many(topic, Array.new(2, "12 test phrase 12"), partition: 1)

        search_criteria[:offset_type] = "timestamp"
        search_criteria[:timestamp] = 0
        search_criteria[:offset] = 3
        search_criteria[:partitions] = %w[all]
      end

      it "expect to ignore the offset" do
        found = runner.call.first.map { |message| [message.partition, message.offset] }

        assert_equal([[0, 0], [0, 1], [0, 2], [0, 3], [1, 0], [1, 1]], found.sort)
      end
    end

    # The clock is moved back, because the broker logs warnings about messages from the future and
    # CI fails on them
    context "when a message has a timestamp later than the search start" do
      let(:topic) { create_topic }
      let(:now) { Time.now }
      let(:offsets) { runner.call.first.map(&:offset).sort }

      before do
        produce(topic, "12 test phrase 12", timestamp: now - 7_200)
        produce(topic, "12 test phrase 12", timestamp: now - 60)
        produce(topic, "12 test phrase 12", timestamp: now - 7_200)

        Time.stubs(:now).returns(now - 3_600)
      end

      context "when searching from an offset" do
        before { search_criteria[:offset_type] = "offset" }

        it { assert_equal([0, 1, 2], offsets) }
      end

      context "when searching from a timestamp" do
        before do
          search_criteria[:offset_type] = "timestamp"
          search_criteria[:timestamp] = ((now.to_f - 10_000) * 1_000).to_i
        end

        it { assert_equal([0, 1, 2], offsets) }
      end

      context "when searching from the latest" do
        it { assert_equal([0], offsets) }
      end
    end

    context "when new messages keep coming in during the search" do
      let(:topic) { create_topic }

      before do
        produce_many(topic, %w[1 2 3])

        matcher = stub
        matcher.stubs(:call).with { produce_many(topic, %w[4 5]) }.returns(true)
        Karafka::Web::Pro::Ui::Lib::Explorer::Search::Matchers::RawPayloadIncludes
          .stubs(:new)
          .returns(matcher)

        search_criteria[:timestamp] = 0
      end

      %w[offset timestamp].each do |offset_type|
        context "when searching from the #{offset_type}" do
          before { search_criteria[:offset_type] = offset_type }

          it "expect to end on the last message from before the search" do
            assert_equal([0, 1, 2], runner.call.first.map(&:offset).sort)
          end
        end
      end
    end

    context "when searching with offset ahead of searched limit" do
      let(:topic) { create_topic(partitions: 10) }
      let(:partitions_count) { 10 }

      before do
        10.times do |partition|
          produce(topic, "12 test phrase 12", partition: partition)
        end

        sleep(1)

        search_criteria[:limit] = 100
        search_criteria[:offset_type] = "timestamp"
        search_criteria[:timestamp] = (Time.now.to_f * 1_000).to_i
        search_criteria[:partitions] = %w[all]
      end

      it { assert_equal(0, runner.call.first.size) }
    end

    context "when searching with offset behind of searched limit" do
      let(:topic) { create_topic(partitions: 10) }
      let(:partitions_count) { 10 }

      before do
        10.times do |partition|
          produce(topic, "12 test phrase 12", partition: partition)
        end

        sleep(1)

        search_criteria[:limit] = 100
        search_criteria[:offset_type] = "timestamp"
        search_criteria[:timestamp] = ((Time.now.to_f - 100) * 1_000).to_i
        search_criteria[:partitions] = %w[all]
      end

      it { assert_equal(10, runner.call.first.size) }
    end
  end
end
