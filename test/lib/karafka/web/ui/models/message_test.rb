# frozen_string_literal: true

describe_current do
  let(:topic) { create_topic }
  let(:partition) { 0 }
  let(:watermark_offsets) { Karafka::Web::Ui::Models::Cluster::WatermarkOffsets.find(topic, partition) }

  describe "#find" do
    let(:msg) { described_class.find(topic, partition, offset) }

    context "when topic does not exist" do
      let(:topic) { generate_topic_name }
      let(:partition) { 0 }
      let(:offset) { 1 }

      it { assert_raises(Rdkafka::RdkafkaError) { msg } }
    end

    context "when partition does not exist" do
      let(:partition) { 1 }
      let(:offset) { 1 }

      it { assert_raises(Rdkafka::RdkafkaError) { msg } }
    end

    context "when offset does not exist" do
      let(:partition) { 0 }
      let(:offset) { 1 }

      it { assert_raises(Karafka::Web::Errors::Ui::NotFoundError) { msg } }
    end

    context "when message exists" do
      let(:partition) { 0 }
      let(:offset) { 1 }

      before { 2.times { |i| produce(topic, i.to_s) } }

      it do
        assert_equal("1", msg.raw_payload)
        assert_equal(1, msg.offset)
      end
    end
  end

  describe "#offset_page" do
    let(:page) do
      described_class.offset_page(topic, partition, start_offset, watermark_offsets)
    end

    context "when topic does not exist" do
      let(:topic) { generate_topic_name }
      let(:start_offset) { 0 }
      let(:watermark_offsets) { Karafka::Web::Ui::Models::Cluster::WatermarkOffsets.new(low: 0, high: 0) }

      it { assert_equal([false, [], false], page) }
    end

    context "when partition does not exist" do
      let(:partition) { 1 }
      let(:start_offset) { 0 }
      let(:watermark_offsets) { Karafka::Web::Ui::Models::Cluster::WatermarkOffsets.new(low: 0, high: 0) }

      it { assert_equal([false, [], false], page) }
    end

    context "when partition is empty" do
      let(:start_offset) { 0 }
      let(:watermark_offsets) { Karafka::Web::Ui::Models::Cluster::WatermarkOffsets.new(low: 0, high: 0) }

      it { assert_equal([false, [], false], page) }
    end

    context "when partition is fully compacted and we start from beginning" do
      let(:start_offset) { 0 }
      let(:watermark_offsets) { Karafka::Web::Ui::Models::Cluster::WatermarkOffsets.new(low: 0, high: 100) }

      it "expect to fill all the compacted with messages dummies" do
        dummies = (0..24).map { |i| [0, i] }.reverse

        assert_equal([25, dummies, false], page)
      end
    end

    context "when partition is fully compacted and we try to go beyond what existed" do
      let(:start_offset) { 100 }
      let(:watermark_offsets) { Karafka::Web::Ui::Models::Cluster::WatermarkOffsets.new(low: 0, high: 100) }

      it "expect to return the most recent page" do
        dummies = (75..99).map { |i| [0, i] }.reverse

        assert_equal([false, dummies, 50], page)
      end
    end

    context "when partition is fully compacted and we start from last" do
      let(:start_offset) { 99 }
      let(:watermark_offsets) { Karafka::Web::Ui::Models::Cluster::WatermarkOffsets.new(low: 0, high: 100) }

      it "expect to fill all the compacted with messages dummies" do
        assert_equal([false, [[0, 99]], 74], page)
      end
    end

    context "when partition is fully compacted and we start from the middle" do
      let(:start_offset) { 50 }
      let(:watermark_offsets) { Karafka::Web::Ui::Models::Cluster::WatermarkOffsets.new(low: 0, high: 100) }

      it "expect to fill all the compacted with messages dummies" do
        dummies = (50..74).map { |i| [0, i] }.reverse

        assert_equal([75, dummies, 25], page)
      end
    end

    context "when there are few regular messages and we fetch beyond that" do
      before { produce_many(topic, (0..6).map(&:to_s)) }

      let(:start_offset) { 50 }

      it "expect to return them in order" do
        refute(page[0])
        assert_equal((0..6).to_a.reverse, page[1].map(&:offset))
        refute(page[2])
      end
    end

    context "when there are few regular messages and we fetch from beginning" do
      before { produce_many(topic, (0..6).map(&:to_s)) }

      let(:start_offset) { 0 }

      it "expect to return them in order" do
        refute(page[0])
        assert_equal((0..6).to_a.reverse, page[1].map(&:offset))
        refute(page[2])
      end
    end

    context "when there are few regular messages and we fetch near the beginning" do
      before { produce_many(topic, (0..6).map(&:to_s)) }

      let(:start_offset) { 2 }

      it "expect to return them in order" do
        refute(page[0])
        assert_equal((2..6).to_a.reverse, page[1].map(&:offset))
        assert_equal(0, page[2])
      end
    end

    context "when there are few regular messages and we fetch from the last" do
      before { produce_many(topic, (0..6).map(&:to_s)) }

      let(:start_offset) { 6 }

      it "expect to return them in order" do
        refute(page[0])
        assert_equal([6], page[1].map(&:offset))
        assert_equal(0, page[2])
      end
    end

    context "when there are messages beyond a single page and we start from beginning" do
      before { produce_many(topic, (0..100).map(&:to_s)) }

      let(:start_offset) { 0 }

      it "expect to return them in order" do
        assert_equal(25, page[0])
        assert_equal((0..24).to_a.reverse, page[1].map(&:offset))
        refute(page[2])
      end
    end

    context "when there are messages beyond a single page and we start from the last one" do
      before { produce_many(topic, (0..99).map(&:to_s)) }

      let(:start_offset) { 99 }

      it "expect to return them in order" do
        refute(page[0])
        assert_equal([99], page[1].map(&:offset))
        assert_equal(74, page[2])
      end
    end

    context "when there are messages beyond a single page and we start from the middle" do
      before { produce_many(topic, (0..99).map(&:to_s)) }

      let(:start_offset) { 50 }

      it "expect to return them in order" do
        assert_equal(75, page[0])
        assert_equal((50..74).to_a.reverse, page[1].map(&:offset))
        assert_equal(25, page[2])
      end
    end

    context "when there is a lot of data and we want the most recent page (-1)" do
      before { produce_many(topic, (0..99).map(&:to_s)) }

      let(:start_offset) { -1 }

      it "expect to return it in order" do
        refute(page[0])
        assert_equal((75..99).to_a.reverse, page[1].map(&:offset))
        assert_equal(50, page[2])
      end
    end

    context "when the oldest messages were removed" do
      before do
        produce_many(topic, (0..99).map(&:to_s))
        Karafka::Admin.delete_records(topic => [{ partition: 0, offset: 60 }])
      end

      [0, 35, 36, 59, 60].each do |offset|
        context "when we start from #{offset}, that is not above the low watermark" do
          let(:start_offset) { offset }

          it "expect to return the full oldest page" do
            assert_equal(75, page[0])
            assert_equal((60..84).to_a.reverse, page[1].map(&:offset))
            refute(page[2])
          end
        end
      end

      [-1, 100, 101, 1_000].each do |offset|
        context "when we start from #{offset}, that points to the most recent page" do
          let(:start_offset) { offset }

          it "expect to return the most recent page" do
            refute(page[0])
            assert_equal((75..99).to_a.reverse, page[1].map(&:offset))
            assert_equal(60, page[2])
          end
        end
      end

      context "when we start right after the low watermark" do
        let(:start_offset) { 61 }

        it "expect to start from the requested offset" do
          assert_equal(75, page[0])
          assert_equal((61..85).to_a.reverse, page[1].map(&:offset))
          assert_equal(60, page[2])
        end
      end

      context "when we start from the last message" do
        let(:start_offset) { 99 }

        it "expect to start from the requested offset" do
          refute(page[0])
          assert_equal([99], page[1].map(&:offset))
          assert_equal(74, page[2])
        end
      end
    end

    context "when the messages left after the removal fit on one page" do
      before do
        produce_many(topic, (0..39).map(&:to_s))
        Karafka::Admin.delete_records(topic => [{ partition: 0, offset: 37 }])
      end

      [-1, 0, 36, 37, 40, 100].each do |offset|
        context "when we start from #{offset}" do
          let(:start_offset) { offset }

          it "expect to return all of them without other pages" do
            refute(page[0])
            assert_equal([39, 38, 37], page[1].map(&:offset))
            refute(page[2])
          end
        end
      end
    end

    context "when all the messages were removed" do
      before do
        produce_many(topic, (0..39).map(&:to_s))
        Karafka::Admin.delete_records(topic => [{ partition: 0, offset: 40 }])
      end

      [-1, 0, 39, 40, 41].each do |offset|
        context "when we start from #{offset}" do
          let(:start_offset) { offset }

          it { assert_equal([false, [], false], page) }
        end
      end
    end
  end
end
