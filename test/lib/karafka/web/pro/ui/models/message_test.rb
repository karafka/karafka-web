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
  describe "#topic_page" do
    let(:result) { described_class.topic_page(topic, partitions_ids, page) }

    let(:topic) { create_topic(partitions: 4) }
    let(:partitions_ids) { (0..3).to_a }
    let(:page) { 1 }

    context "when there is no data in any of the partitions" do
      it { assert_equal([[], false], result) }
    end

    context "when we try to reach beyond first page on empty" do
      let(:page) { 2 }

      it { assert_equal([[], false], result) }
    end

    context "when there is some data in the first partition only" do
      before { produce_many(topic, (0..3).map(&:to_s), partition: 0) }

      it "expect to return this data" do
        assert_equal([3, 2, 1, 0], result[0].map(&:offset))
        refute(result[1])
      end
    end

    context "when there is some data in each of the partitions" do
      before do
        produce(topic, "0", partition: 0)
        produce(topic, "1", partition: 1)
        produce(topic, "2", partition: 2)
        produce(topic, "3", partition: 3)
      end

      it "expect to return this data" do
        assert_equal([0, 0, 0, 0], result[0].map(&:offset))
        assert_equal([0, 1, 2, 3], result[0].map(&:partition))
        refute(result[1])
      end
    end

    context "when records below the high watermark were deleted from one partition" do
      before do
        produce_many(topic, (0..9).map(&:to_s), partition: 0)
        produce_many(topic, %w[0 1], partition: 1)
        Karafka::Admin.delete_records(topic => [{ partition: 0, offset: 8 }])
      end

      it "expect not to return rows below the low watermark" do
        assert_equal(
          [[0, 9], [0, 8], [1, 1], [1, 0]],
          result[0].map { |message| [message.partition, message.offset] }
        )
        refute(result[1])
      end
    end

    context "when the last offset of a partition page is a transaction marker" do
      let(:partitions_ids) { [0, 1] }
      let(:rows) do
        result[0].map { |row| row.is_a?(Array) ? row : [row.partition, row.offset] }
      end

      before do
        produce_many(topic, Array.new(27, "1"), partition: 0)
        # Message under 27 and its marker under 28
        produce(topic, "1", partition: 0, type: :transactional)
        produce_many(topic, Array.new(22, "1"), partition: 0)
        produce_many(topic, Array.new(3, "1"), partition: 1)
      end

      it "expect the first page to end right after the marker" do
        assert_equal((29..50).to_a.reverse.map { |i| [0, i] } + [[1, 2], [1, 1], [1, 0]], rows)
        assert(result[1])
      end

      context "when on the page with the marker" do
        let(:page) { 2 }

        it "expect not to include the message from the previous page" do
          assert_equal((4..28).to_a.reverse.map { |i| [0, i] }, rows)
          assert_equal([0, 28], result[0].first)
          assert(result[1])
        end
      end
    end

    context "when all the records of a partition were deleted" do
      before do
        produce_many(topic, %w[0 1 2], partition: 0)
        Karafka::Admin.delete_records(topic => [{ partition: 0, offset: 3 }])
      end

      it { assert_equal([[], false], result) }
    end

    context "when there are more partitions than space on the first page but data only beyond" do
      let(:topic) { create_topic(partitions: 100) }
      let(:partitions_ids) { (25..29).to_a }

      before do
        produce(topic, "0", partition: 24)
        produce(topic, "0", partition: 25)
        produce(topic, "1", partition: 26)
        produce(topic, "2", partition: 27)
        produce(topic, "3", partition: 28)
      end

      it "expect to fetch from partitions we want" do
        assert_equal([0, 0, 0, 0], result[0].map(&:offset))
        assert_equal((25..28).to_a, result[0].map(&:partition))
        refute(result[1])
      end
    end

    context "when there are many partitions on the page" do
      let(:topic) { create_topic(partitions: 25) }
      let(:partitions_ids) { (0..24).to_a }

      before do
        produce_many(topic, %w[0 1], partition: 3)
        produce(topic, "2", partition: 24)

        offsets = Karafka::Admin.read_watermark_offsets(topic => partitions_ids)

        Karafka::Admin
          .expects(:read_watermark_offsets)
          .once
          .with({ topic => partitions_ids })
          .returns(offsets)
      end

      it "expect to read watermark offsets of all of them in one admin call" do
        assert_equal([[3, 1], [3, 0], [24, 0]], result[0].map { |message| [message.partition, message.offset] })
        refute(result[1])
      end
    end
  end

  describe "#recent" do
    let(:result) { described_class.recent(topic, partitions_ids) }
    let(:found) { [result.partition, result.offset] }

    let(:topic) { create_topic(partitions: 30) }
    let(:partitions_ids) { (0..29).to_a }
    # In the past, because the broker logs warnings about messages from the future and CI fails on
    # them
    let(:base_time) { Time.at(Time.now.to_i - 3_600) }

    context "when there is no data in any of the partitions" do
      it { assert_nil(result) }
    end

    context "when a partition with fewer messages has the newest one" do
      before do
        produce_many(topic, Array.new(5, "1"), partition: 0, timestamp: base_time - 10)
        produce(topic, "1", partition: 17, timestamp: base_time)
        produce(topic, "1", partition: 29, timestamp: base_time - 5)
      end

      it { assert_equal([17, 0], found) }
    end

    # We first read 15 out of 30 partitions with data: every second one, including the last one
    context "when all the partitions have data" do
      before { 30.times { |i| produce(topic, "1", partition: i, timestamp: base_time - 60 + i) } }

      it "expect not to read the partitions that have nothing newer" do
        read = []
        iterator = Karafka::Pro::Iterator.new({ topic => { 27 => 0, 29 => 0 } })

        Karafka::Pro::Iterator
          .expects(:new)
          .once
          .with { |topics, **| read = topics.fetch(topic).keys }
          .returns(iterator)

        assert_equal([29, 0], found)
        assert_equal((1..29).step(2).to_a, read.sort)
      end

      context "when the newest message is in a partition that is not read first" do
        before { produce_many(topic, %w[1 2], partition: 16, timestamp: base_time) }

        it { assert_equal([16, 2], found) }
      end

      context "when a not read partition has a message with the same timestamp" do
        before do
          produce(topic, "1", partition: 29, timestamp: base_time)
          produce(topic, "1", partition: 28, timestamp: base_time)
        end

        it { assert_equal([28, 1], found) }
      end

      context "when a not read partition has the same timestamp but loses the tie" do
        before do
          produce(topic, "1", partition: 1, timestamp: base_time)
          produce(topic, "1", partition: 2, timestamp: base_time)
        end

        it "expect not to read it" do
          iterator = Karafka::Pro::Iterator.new({ topic => { 1 => 0, 29 => 0 } })
          Karafka::Pro::Iterator.expects(:new).once.returns(iterator)

          assert_equal([1, 1], found)
        end
      end

      context "when a not read partition gets a newer message after we read the watermarks" do
        it "expect not to read its older messages" do
          iterator = Karafka::Pro::Iterator.new({ topic => { 29 => 0 } })
          produced = nil

          Karafka::Pro::Iterator
            .expects(:new)
            .once
            .with { produced ||= produce(topic, "1", partition: 2, timestamp: base_time + 60) }
            .returns(iterator)

          assert_equal([29, 0], found)
        end
      end

      context "when a partition with older data ends with transaction markers" do
        before do
          produce(topic, "1", partition: 29, type: :transactional, timestamp: base_time)

          # The marker has the broker time, so only a message sent after it is not older. On equal
          # timestamps the lower partition wins.
          produce(topic, "1", partition: 27)
        end

        it "expect not to look further back in it" do
          iterator = Karafka::Pro::Iterator.new({ topic => { 27 => 0, 29 => 2 } })
          Karafka::Pro::Iterator.expects(:new).once.returns(iterator)

          assert_equal([27, 1], found)
        end
      end
    end

    context "when messages have equal timestamps" do
      let(:partitions_ids) { [4, 20] }

      before do
        produce_many(topic, %w[1 2], partition: 20, timestamp: base_time)
        produce_many(topic, %w[1 2 3], partition: 4, timestamp: base_time)
      end

      it "expect to pick the highest offset of the lowest partition" do
        assert_equal([4, 2], found)
      end
    end

    context "when the newest message of a single partition is not the last one" do
      let(:partitions_ids) { [3] }

      before do
        produce(topic, "1", partition: 3, timestamp: base_time - 10)
        produce(topic, "1", partition: 3, timestamp: base_time)
        produce_many(topic, %w[1 2 3], partition: 3, timestamp: base_time - 5)
        produce(topic, "1", partition: 4, timestamp: base_time + 5)
      end

      it { assert_equal([3, 1], found) }
    end

    context "when an old message of a partition has a later timestamp than the newer ones" do
      let(:partitions_ids) { [3] }

      before do
        produce(topic, "1", partition: 3, timestamp: base_time + 600)
        produce_many(topic, Array.new(30, "1"), partition: 3, timestamp: base_time)
      end

      it "expect to compare only the messages from the end of the partition" do
        assert_equal([3, 30], found)
      end
    end

    context "when the partition with the newest message ends with transaction markers" do
      before do
        produce(topic, "1", partition: 0, timestamp: base_time - 10)

        # Each of the transactions leaves its own marker after the message
        produce(topic, "1", partition: 29, type: :transactional, timestamp: base_time)

        10.times do
          PRODUCERS.transactional.transaction do
            PRODUCERS.transactional.produce_sync(
              topic: topic, payload: "1", partition: 29, timestamp: base_time + 5
            )
            raise(WaterDrop::AbortTransaction)
          end
        end
      end

      it "expect to look further back in this partition" do
        assert_equal([29, 0], found)
      end
    end

    context "when a partition has only transaction markers left" do
      before do
        produce(topic, "1", partition: 1, timestamp: base_time)
        produce(topic, "1", partition: 29, type: :transactional, timestamp: base_time)
        Karafka::Admin.delete_records(topic => [{ partition: 29, offset: 1 }])
      end

      it { assert_equal([1, 0], found) }

      context "when we look only in this partition" do
        let(:partitions_ids) { [29] }

        it "expect to stop once the whole partition was checked" do
          iterator = Karafka::Pro::Iterator.new({ topic => { 29 => 1 } })
          Karafka::Pro::Iterator.expects(:new).once.returns(iterator)

          assert_nil(result)
        end
      end
    end

    context "when a transaction is open in one of the partitions" do
      let(:found_during_transaction) do
        found_message = nil

        PRODUCERS.transactional.transaction do
          PRODUCERS.transactional.produce_many_sync(
            Array.new(30) { { topic: topic, payload: "1", partition: 29, timestamp: base_time + 60 } }
          )

          # A read of the open transaction would not end before the transaction does
          found_message = Thread.new { found }.join(15)&.value
        end

        found_message
      end

      before { produce(topic, "1", partition: 0, timestamp: base_time - 10) }

      context "when this partition has the newest readable message" do
        before { produce(topic, "1", partition: 29, timestamp: base_time) }

        it { assert_equal([29, 0], found_during_transaction) }

        context "when we look only in this partition" do
          let(:partitions_ids) { [29] }

          it { assert_equal([29, 0], found_during_transaction) }
        end
      end

      context "when there are only transaction markers right before it" do
        before do
          produce(topic, "1", partition: 29, type: :transactional, timestamp: base_time)

          3.times do
            PRODUCERS.transactional.transaction do
              PRODUCERS.transactional.produce_sync(
                topic: topic, payload: "1", partition: 29, timestamp: base_time + 5
              )
              raise(WaterDrop::AbortTransaction)
            end
          end
        end

        it { assert_equal([29, 0], found_during_transaction) }
      end

      context "when this partition has no other messages" do
        it { assert_equal([0, 0], found_during_transaction) }
      end
    end

    context "when there is no message at the end of a long partition" do
      before { produce_many(topic, Array.new(1_200, "1"), partition: 29) }

      it "expect to look 4 times, each time 8 times further back, and stop" do
        starts = []

        Karafka::Pro::Iterator
          .stubs(:new)
          .with { |topics, **| starts << topics.fetch(topic) }
          .returns([])

        assert_nil(result)
        assert_equal([1_198, 1_182, 1_054, 30].map { |offset| { 29 => offset } }, starts)
      end
    end

    context "when reading from a partition" do
      let(:partitions_ids) { [0] }

      before { produce(topic, "1", partition: 0, timestamp: base_time) }

      it "expect not to wait on the broker for new messages" do
        settings = nil
        iterator = Karafka::Pro::Iterator.new({ topic => { 0 => 0 } })

        Karafka::Pro::Iterator
          .expects(:new)
          .with { |_, **options| settings = options.fetch(:settings) }
          .returns(iterator)

        assert_equal([0, 0], found)
        assert_equal(10, settings.fetch(:"fetch.wait.max.ms"))
        assert_equal("beginning", settings.fetch(:"auto.offset.reset"))
      end
    end

    context "when messages are produced after the watermark offsets were read" do
      let(:partitions_ids) { [0] }

      before do
        produce(topic, "1", partition: 0, timestamp: base_time)

        iterator = Karafka::Pro::Iterator.new({ topic => { 0 => 0 } })
        produced = nil

        Karafka::Pro::Iterator
          .stubs(:new)
          .with { produced ||= produce_many(topic, %w[2 3], partition: 0, timestamp: base_time) }
          .returns(iterator)
      end

      it "expect not to follow them" do
        assert_equal([0, 0], found)
      end
    end
  end
end
