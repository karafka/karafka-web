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
  let(:app) { Karafka::Web::Pro::Ui::App }

  let(:topic) { create_topic(partitions: partitions) }
  let(:partitions) { 1 }
  let(:estimator) { Karafka::Pro::Processing::ConsumerGroups::VirtualPartitions::Estimator }
  let(:run_params) { "concurrency=5&distribution=consistent&batch_size=100&sample_size=1000" }

  describe "#show" do
    let(:no_data_msg) { "Those partitions are empty and there is no data to estimate" }
    let(:many_partitions_msg) { "the estimate is computed based only" }
    let(:timeout_msg) { "The estimation did not finish within the time limit" }
    let(:key_grouping_msg) { "Messages are grouped by their key" }
    let(:share_groups_msg) { "It applies to consumer groups only, not to share groups" }

    context "when trying to estimate a non-existing topic" do
      before { get "topics/#{generate_topic_name}/consumer_groups/virtual_partitions" }

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end

    context "when the topic is internal and internal topics are hidden" do
      let(:internal_topic) { "__#{generate_topic_name}" }

      before do
        create_topic(topic_name: internal_topic)
        get "topics/#{internal_topic}/consumer_groups/virtual_partitions"
      end

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end

    context "when opening the page without params" do
      before do
        estimator.expects(:new).never
        produce_many(topic, Array.new(10, ""))
        get "topics/#{topic}/consumer_groups/virtual_partitions"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_title("Topic #{topic} Virtual Partitions (Consumer Groups)")
        assert_body('name="concurrency"')
        assert_body('name="sample_size"')
        assert_body('max="128"')
        assert_body('max="10000"')
        assert_body(key_grouping_msg)
        assert_body(share_groups_msg)
        assert_body('custom-tab active"')
        assert_body("Virtual Partitions (Consumer Groups)")
        refute_body("Verdict:")
        refute_body(no_data_msg)
      end
    end

    context "when estimating an empty topic" do
      before { get "topics/#{topic}/consumer_groups/virtual_partitions?#{run_params}" }

      it do
        assert_ok
        assert_body(no_data_msg)
        refute_body("Verdict:")
      end
    end

    context "when estimating an empty topic with many partitions" do
      let(:partitions) { 100 }

      before { get "topics/#{topic}/consumer_groups/virtual_partitions?#{run_params}" }

      it do
        assert_ok
        assert_body(pagination)
        assert_body(no_data_msg)
        assert_body(many_partitions_msg)
      end
    end

    context "when estimating a topic with keyed messages" do
      let(:partitions) { 2 }

      before do
        messages = Array.new(200) do |i|
          { topic: topic, payload: "", key: "key-#{i % 20}", partition: i % 2 }
        end

        PRODUCERS.regular.produce_many_sync(messages)

        get "topics/#{topic}/consumer_groups/virtual_partitions?#{run_params}"
      end

      it do
        assert_ok
        assert_body("Verdict:")
        assert_body("Score:")
        assert_body("Active VPs:")
        assert_body("Messages: 200")
        assert_body("explorer/topics/#{topic}/0\"")
        assert_body("explorer/topics/#{topic}/1\"")
        assert_body('title="Show in the Explorer"')
        assert_body("grouped by message key")
        assert_body(share_groups_msg)
        refute_body("key-1")
        refute_body(no_data_msg)
      end
    end

    context "when sorting the estimated partitions" do
      let(:partitions) { 2 }

      before do
        messages = Array.new(30) do |i|
          { topic: topic, payload: "", key: "key-#{i}", partition: (i < 10) ? 0 : 1 }
        end

        PRODUCERS.regular.produce_many_sync(messages)

        get "topics/#{topic}/consumer_groups/virtual_partitions?#{run_params}&sort=messages+desc"
      end

      it do
        assert_ok
        assert_operator(
          body.index("explorer/topics/#{topic}/1\""),
          :<,
          body.index("explorer/topics/#{topic}/0\"")
        )
      end
    end

    context "when sorting by a metric with an empty partition on the page" do
      let(:partitions) { 3 }

      before do
        messages = Array.new(100) do |i|
          partition = (i < 50) ? 0 : 1
          key = partition.zero? ? "same" : "key-#{i}"

          { topic: topic, payload: "", key: key, partition: partition }
        end

        PRODUCERS.regular.produce_many_sync(messages)

        get "topics/#{topic}/consumer_groups/virtual_partitions?#{run_params}&sort=avg_speedup+desc"
      end

      it "sorts the partitions with data and lists the empty one last" do
        assert_ok

        positions = (0..2).map { |partition| body.index("explorer/topics/#{topic}/#{partition}\"") }

        assert_operator(positions[1], :<, positions[0])
        assert_operator(positions[0], :<, positions[2])
      end
    end

    context "when an empty partition comes before partitions with data" do
      let(:partitions) { 3 }

      before do
        messages = Array.new(30) do |i|
          { topic: topic, payload: "", key: "key-#{i}", partition: (i < 10) ? 1 : 2 }
        end

        PRODUCERS.regular.produce_many_sync(messages)
      end

      {
        "" => [0, 1, 2],
        "&sort=partition_id+asc" => [0, 1, 2],
        "&sort=partition_id+desc" => [2, 1, 0],
        "&sort=messages+asc" => [0, 1, 2],
        "&sort=messages+desc" => [2, 1, 0],
        "&sort=avg_speedup+asc" => [1, 2, 0],
        "&sort=avg_speedup+desc" => [2, 1, 0]
      }.each do |sort, expected|
        context "when sorting with #{sort.inspect}" do
          before { get "topics/#{topic}/consumer_groups/virtual_partitions?#{run_params}#{sort}" }

          it "renders the partitions in the expected order" do
            assert_ok

            positions = (0..2).to_h do |partition|
              [partition, body.index("explorer/topics/#{topic}/#{partition}\"")]
            end

            assert_equal(expected, positions.keys.sort_by { |partition| positions[partition] })
          end
        end
      end
    end

    context "when estimating with non-default settings" do
      let(:custom_params) { "concurrency=7&distribution=balanced&batch_size=3&sample_size=10000" }
      let(:estimator_instance) do
        estimator.new(
          concurrency: 7,
          distribution: :balanced,
          batch_size: 3,
          sample_size: 10_000,
          details: true
        )
      end
      let(:captured) { {} }

      before do
        produce_many(topic, Array.new(10, ""), key: "key")

        instance = estimator_instance
        estimator
          .stubs(:new)
          .with { |kwargs| captured.merge!(kwargs).is_a?(Hash) }
          .returns(instance)

        get "topics/#{topic}/consumer_groups/virtual_partitions?#{custom_params}"
      end

      it "passes the form values to the estimator and shows them" do
        assert_ok
        assert_equal(
          { concurrency: 7, distribution: :balanced, batch_size: 3, sample_size: 10_000 },
          captured.except(:partitioner, :details)
        )
        assert_body("Concurrency: 7")
        assert_body("distribution: balanced")
        assert_body("batch size: 3")
        assert_body("sample size: #{amount(10_000)}")
      end
    end

    context "when estimating a topic with more partitions than one page" do
      let(:partitions) { 30 }

      before do
        produce_many(topic, Array.new(10, ""), key: "key", partition: 0)
        produce_many(topic, Array.new(20, ""), key: "key", partition: 20)
      end

      context "when on the first page" do
        before { get "topics/#{topic}/consumer_groups/virtual_partitions?#{run_params}" }

        it "estimates only the partitions of that page" do
          assert_ok
          assert_body(many_partitions_msg)
          assert_body("Messages: 10")
          assert_body("Partitions: 0 to 14")
          assert_body("explorer/topics/#{topic}/0\"")
          refute_body("explorer/topics/#{topic}/20\"")
        end
      end

      context "when on the second page" do
        before { get "topics/#{topic}/consumer_groups/virtual_partitions?#{run_params}&page=2" }

        it "estimates only the partitions of that page" do
          assert_ok
          assert_body("Messages: 20")
          assert_body("Partitions: 15 to 29")
          assert_body("explorer/topics/#{topic}/20\"")
          refute_body("explorer/topics/#{topic}/0\"")
        end
      end
    end

    context "when the time limit is reached during the read" do
      let(:runner) { Karafka::Web::Pro::Ui::Lib::Topics::ConsumerGroups::VirtualPartitions::Runner }

      before do
        produce_many(topic, Array.new(100, ""))
        runner.any_instance.stubs(:monotonic_now).returns(0, 0, 1_000_000)
        get "topics/#{topic}/consumer_groups/virtual_partitions?#{run_params}"
      end

      it "shows the notice and the next estimation works" do
        assert_ok
        assert_body(timeout_msg)
        refute_body("Verdict:")

        get "topics/#{topic}/consumer_groups/virtual_partitions?#{run_params}"

        assert_ok
        refute_body(timeout_msg)
        assert_body("Messages: 100")
      end
    end

    {
      "concurrency=0" => "concurrency: must be an integer from 1 to the configured maximum",
      "concurrency=5abc" => "concurrency: must be an integer from 1 to the configured maximum",
      "concurrency=129" => "concurrency: must be an integer from 1 to the configured maximum",
      "batch_size=10001" => "batch_size: must be an integer from 1 to the configured maximum",
      "distribution=unknown" => "distribution: must be either consistent or balanced",
      "batch_size=0" => "batch_size: must be an integer from 1 to the configured maximum",
      "sample_size=1234" => "sample_size: must be one of the allowed sample sizes"
    }.each do |invalid, message|
      context "when params are invalid (#{invalid})" do
        before do
          estimator.expects(:new).never
          params = run_params.split("&").to_h { |pair| pair.split("=") }
          key, value = invalid.split("=")
          params[key] = value

          get "topics/#{topic}/consumer_groups/virtual_partitions?#{URI.encode_www_form(params)}"
        end

        it do
          assert_ok
          assert_body("Please Correct the Following Errors Before Continuing")
          assert_body(message)
          assert_body('name="concurrency"')
          refute_body("Verdict:")
        end
      end
    end
  end
end
