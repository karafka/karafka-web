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

  let(:form) do
    { concurrency: "5", distribution: distribution, batch_size: "7", sample_size: "20" }
  end

  # Partition 0 is empty, partition 1 has more messages than the sample size, 2 has less and
  # partition 3 is not requested
  let(:messages) do
    { 1 => 45, 2 => 10, 3 => 5 }.flat_map do |partition, count|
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

    %w[consistent balanced].each do |name|
      context "when the distribution is #{name}" do
        let(:distribution) { name }

        let(:expected) do
          estimator.new(
            concurrency: 5,
            distribution: name.to_sym,
            batch_size: 7,
            sample_size: 20
          ).call(topic, partitions: partitions)
        end

        it "returns the same stats as the estimator reading the topic on its own" do
          result = runner.call

          assert_equal([0, 1, 2], result[:partitions].keys)
          assert_equal([0, 20, 10], result[:partitions].values.map { |stats| stats[:messages] })
          assert_equal(expected[:partitions], result[:partitions])
          assert_equal(expected[:summary], result[:summary])
          assert_equal(topic, result[:topic_name])
        end
      end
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
      assert_equal({ yield_nil: true }, options)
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
