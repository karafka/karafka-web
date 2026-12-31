# frozen_string_literal: true

describe_current do
  let(:admin) { described_class }
  let(:not_found_error) { Karafka::Web::Errors::Ui::NotFoundError }

  context "when the topic name is not a valid Kafka topic name" do
    let(:topic_name) { "a" * 513 }

    before do
      Karafka::Admin.expects(:topic_info).never
      Karafka::Admin.expects(:read_watermark_offsets).never
      Karafka::Admin.expects(:read_topic).never
      Karafka::Admin.expects(:with_admin).never
    end

    it { assert_raises(not_found_error) { admin.topic_info(topic_name) } }
    it { assert_raises(not_found_error) { admin.topic_info("..") } }
    it { assert_raises(not_found_error) { admin.read_watermark_offsets(topic_name, 0) } }
    it { assert_raises(not_found_error) { admin.read_watermark_offsets("valid" => [0], topic_name => [0]) } }
    it { assert_raises(not_found_error) { admin.read_topic(topic_name, 0, 1) } }
    it { assert_raises(not_found_error) { admin.with_offsets_reader(topic_name) { flunk } } }
  end

  context "when the topic name is the longest valid one" do
    let(:topic_name) { "a" * 249 }

    it "reaches the cluster" do
      Karafka::Admin.expects(:topic_info).with(topic_name).returns({})

      assert_equal({}, admin.topic_info(topic_name))
    end
  end

  context "when the topic name is made of dots only but valid" do
    it "reaches the cluster" do
      Karafka::Admin.expects(:topic_info).with("...").returns({})

      assert_equal({}, admin.topic_info("..."))
    end
  end

  context "when reading watermark offsets of a valid topic" do
    let(:topic) { create_topic }

    it { assert_equal([0, 0], admin.read_watermark_offsets(topic, 0)) }
    it { assert_equal({ topic => { 0 => [0, 0] } }, admin.read_watermark_offsets(topic => [0])) }
  end

  context "when using the offsets reader" do
    let(:topic) { create_topic(partitions: 2) }
    # In the past, because the broker logs warnings about messages from the future and CI fails on
    # them
    let(:base_time) { Time.at(Time.now.to_i - 3_600) }

    before do
      produce(topic, "1", partition: 1, timestamp: base_time - 10)
      produce(topic, "2", partition: 1, timestamp: base_time)
      produce(topic, "3", partition: 1, timestamp: base_time + 10)
      Karafka::Admin.delete_records(topic => [{ partition: 1, offset: 1 }])
    end

    it "expect to look up offsets by position and by time" do
      result = admin.with_offsets_reader(topic) do |reader|
        [
          reader.call(0 => :earliest, 1 => :earliest),
          reader.call(0 => :latest, 1 => :latest),
          reader.call(0 => 0, 1 => (base_time.to_i * 1_000) + 1),
          reader.call(1 => (base_time.to_i + 11) * 1_000)
        ]
      end

      assert_equal([{ 0 => 0, 1 => 1 }, { 0 => 0, 1 => 3 }, { 0 => -1, 1 => 2 }, { 1 => -1 }], result)
    end

    it "expect to exclude open transactions from the latest offsets only when asked to" do
      result = nil

      PRODUCERS.transactional.transaction do
        PRODUCERS.transactional.produce_sync(topic: topic, payload: "4", partition: 1)

        result = admin.with_offsets_reader(topic) do |reader|
          [
            reader.call(1 => :latest),
            reader.call({ 1 => :latest }, Karafka::Admin::IsolationLevels::READ_COMMITTED)
          ]
        end
      end

      assert_equal([{ 1 => 4 }, { 1 => 3 }], result)
    end
  end
end
