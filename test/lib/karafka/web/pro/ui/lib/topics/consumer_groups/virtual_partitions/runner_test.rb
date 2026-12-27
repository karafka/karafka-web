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
  let(:runner) { described_class.new(topic, partitions, form) }
  let(:topic) { create_topic(partitions: 4) }
  let(:partitions) { [0, 1, 2] }
  let(:estimator) { Karafka::Pro::Processing::ConsumerGroups::VirtualPartitions::Estimator }
  let(:vp_config) { Karafka::Web.config.ui.topics.consumer_groups.virtual_partitions }
  let(:distribution) { "consistent" }
  let(:batch_size) { 7 }
  let(:sample_size) { 20 }

  let(:form) do
    {
      concurrency: "5",
      distribution: distribution,
      batch_size: batch_size.to_s,
      sample_size: sample_size.to_s
    }
  end

  # Partition 0 is empty, partition 1 has more messages than any sample size, 2 has less and
  # partition 3 is not requested
  let(:messages) do
    { 1 => 2_650, 2 => 10, 3 => 5 }.flat_map do |partition, count|
      Array.new(count) do |i|
        key = (i % 4).zero? ? nil : "key-#{i % 9}"

        { topic: topic, payload: "", key: key, partition: partition }
      end
    end
  end

  context "when the estimation ends at the time limit" do
    before do
      PRODUCERS.regular.produce_many_sync(messages)
      # The whole run happens exactly at the limit, which is still allowed
      runner.stubs(:monotonic_now).returns(0, vp_config.timeout)
    end

    %w[consistent balanced].product([[7, 20], [1, 20], [300, 2_600]]).each do |name, (batch, sample)|
      context "when the distribution is #{name}, batch size #{batch} and sample size #{sample}" do
        let(:distribution) { name }
        let(:batch_size) { batch }
        let(:sample_size) { sample }

        let(:expected) do
          estimator.new(
            concurrency: 5,
            distribution: name.to_sym,
            batch_size: batch_size,
            sample_size: sample_size
          ).call(topic, partitions: partitions)
        end

        it "returns the same stats as the estimator reading the topic on its own" do
          result = runner.call
          sampled = result[:partitions].values.map { |stats| stats[:messages] }

          assert_equal([0, 1, 2], result[:partitions].keys)
          assert_equal([0, sample_size, 10], sampled)
          assert_equal(expected[:partitions], result[:partitions])
          assert_equal(expected[:summary], result[:summary])
          assert_equal(topic, result[:topic_name])
        end
      end
    end
  end

  context "when the sample is bigger than what is analyzed at once" do
    let(:batch_size) { 300 }
    let(:sample_size) { 10_000 }
    let(:iterator) { stub }
    let(:analyzed) { [] }

    # Same as the real estimator but it also tracks how many messages it got at once
    let(:tracking_estimator) do
      sizes = analyzed

      Class.new(estimator) do
        define_method(:analyze) do |messages|
          sizes << messages.size
          super(messages)
        end
      end.new(concurrency: 5, distribution: :consistent, batch_size: 300, sample_size: 10_000, details: true)
    end

    before do
      yields = Array.new(2_500) do |i|
        [OpenStruct.new(topic: topic, partition: 1, offset: i, raw_key: "key-#{i}")]
      end

      iterator.stubs(:each).multiple_yields(*yields)
      Karafka::Pro::Iterator.stubs(:new).returns(iterator)
      instance = tracking_estimator
      estimator.stubs(:new).returns(instance)
    end

    it "analyzes whole batches while reading" do
      result = runner.call

      assert_equal([1_200, 1_200, 100], analyzed)
      assert_equal(2_500, result[:summary][:messages])
      assert_equal(9, result[:summary][:batches])
    end
  end

  context "when all the partitions are empty" do
    let(:partitions) { [0, 1] }

    it "returns all of them without any stats" do
      result = runner.call

      assert_equal([0, 1], result[:partitions].keys)
      assert_equal([nil, nil], result[:partitions].values.map { |stats| stats[:score] })
      assert_equal(0, result[:summary][:batches])
    end
  end

  context "when the time limit is reached during the read" do
    before do
      PRODUCERS.regular.produce_many_sync(messages)
      vp_config.stubs(:timeout).returns(1_000)
      # The run start, the first message within the limit and the second one after it
      runner.stubs(:monotonic_now).returns(0, 1_000, 1_001)
      estimator.any_instance.expects(:analyze).never
    end

    it { assert_nil(runner.call) }
  end

  context "when Kafka returns no messages until the time limit" do
    let(:iterator) { stub }
    let(:options) { {} }

    before do
      vp_config.stubs(:timeout).returns(1_000)
      runner.stubs(:monotonic_now).returns(0, 500, 1_001)
      iterator.stubs(:each).multiple_yields([nil], [nil])
      Karafka::Pro::Iterator
        .stubs(:new)
        .with { |_, **kwargs| options.merge!(kwargs).is_a?(Hash) }
        .returns(iterator)
      estimator.any_instance.expects(:analyze).never
    end

    it "stops because the iterator yields also without messages" do
      assert_nil(runner.call)
      assert(options[:yield_nil])
    end

    it "limits how much librdkafka prefetches" do
      runner.call

      assert_equal(
        {
          "auto.offset.reset": "beginning",
          "queued.max.messages.kbytes": 1_024,
          "fetch.queue.backoff.ms": 10
        },
        options[:settings]
      )
    end
  end

  %w[consistent balanced].each do |name|
    context "when the time limit is reached during the #{name} analysis" do
      let(:distribution) { name }
      let(:iterator) { stub }

      before do
        yields = Array.new(3) do |i|
          [stub(topic: topic, partition: 1, offset: i, raw_key: "key-#{i}")]
        end

        iterator.stubs(:each).multiple_yields(*yields)
        Karafka::Pro::Iterator.stubs(:new).returns(iterator)
        vp_config.stubs(:timeout).returns(1_000)
        # The run start, 3 messages read and the first one analyzed within the limit
        runner.stubs(:monotonic_now).returns(0, 0, 0, 0, 0, 1_001)
      end

      it { assert_nil(runner.call) }
    end
  end
end
