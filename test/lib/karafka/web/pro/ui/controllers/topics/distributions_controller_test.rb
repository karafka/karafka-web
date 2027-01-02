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

  describe "#show" do
    let(:no_data_msg) { "Those partitions are empty and do not contain any data" }
    let(:many_partitions_msg) { "distribution results are computed based only" }

    context "when topics management is enabled" do
      before { get "topics/#{topic}/distribution" }

      it "expect the increase partitions button to be enabled" do
        assert_ok
        assert_title("Topic #{topic} Distribution")
        assert_body('title="Add more partitions to this topic"')
        refute_body("btn btn-primary btn-sm btn-disabled")
      end
    end

    context "when topics management is disabled" do
      before do
        Karafka::Web.config.ui.topics.management.active = false

        get "topics/#{topic}/distribution"
      end

      it "expect the increase partitions button to be disabled with the reason" do
        assert_ok
        assert_body('class="btn btn-primary btn-sm btn-disabled"')
        refute_body("distribution/edit")
        assert_body('title="Topics management is disabled in the Web UI configuration"')
      end
    end

    context "when trying to read distribution of a non-existing topic" do
      before { get "topics/#{generate_topic_name}/distribution" }

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end

    context "when the topic is internal and internal topics are hidden" do
      let(:internal_topic) { "__#{generate_topic_name}" }

      before do
        create_topic(topic_name: internal_topic)
        get "topics/#{internal_topic}/distribution"
      end

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end

    context "when the topic is internal and internal topics are visible" do
      let(:internal_topic) { "__#{generate_topic_name}" }

      before do
        Karafka::Web.config.ui.visibility.stubs(:internal_topics).returns(true)

        create_topic(topic_name: internal_topic)
        get "topics/#{internal_topic}/distribution"
      end

      it do
        assert_ok
        assert_body(internal_topic)
      end
    end

    context "when getting distribution of an existing empty topic" do
      before { get "topics/#{topic}/distribution" }

      it do
        assert_ok
        assert_body(breadcrumbs)
        refute_body(pagination)
        refute_body("chartjs-bar")
        assert_body(topic)
        assert_body(no_data_msg)
      end
    end

    context "when getting distribution of an existing empty topic with multiple partitions" do
      let(:partitions) { 100 }

      before { get "topics/#{topic}/distribution" }

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body(pagination)
        refute_body("chartjs-bar")
        assert_body(topic)
        assert_body(no_data_msg)
        assert_body(many_partitions_msg)
      end
    end

    context "when getting distribution of an existing topic with one partition and data" do
      before do
        produce_many(topic, Array.new(100, ""))
        get "topics/#{topic}/distribution"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        refute_body(pagination)
        refute_body("chartjs-bar")
        assert_body(topic)
        assert_body("100.0%")
        refute_body(no_data_msg)
      end
    end

    context "when getting distribution of an existing topic with few partitions and data" do
      let(:partitions) { 5 }

      before do
        5.times { |i| produce_many(topic, Array.new(100, ""), partition: i) }

        get "topics/#{topic}/distribution"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        refute_body(pagination)
        assert_body("chartjs-bar")
        assert_body(topic)
        assert_body("20.0%")
        refute_body(no_data_msg)
        refute_body(many_partitions_msg)
      end
    end

    context "when getting distribution of an existing topic with many partitions and data" do
      let(:partitions) { 100 }

      before do
        100.times { |i| produce_many(topic, Array.new(10, ""), partition: i) }

        get "topics/#{topic}/distribution"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body(pagination)
        assert_body("chartjs-bar")
        assert_body(topic)
        assert_body("4.0%")
        refute_body(no_data_msg)
        assert_body(many_partitions_msg)
      end
    end

    context "when getting distribution of a topic with many partitions and data page 2" do
      let(:partitions) { 100 }

      before do
        100.times { |i| produce_many(topic, Array.new(10, ""), partition: i) }

        get "topics/#{topic}/distribution?page=2"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body(pagination)
        assert_body("chartjs-bar")
        assert_body(topic)
        assert_body("4.0%")
        assert_body('/25">')
        refute_body(no_data_msg)
        assert_body(many_partitions_msg)
      end
    end
  end

  describe "#edit" do
    let(:topic_name) { generate_topic_name }
    let(:setup_topic) { create_topic(topic_name: topic_name) }

    context "when the topic is internal and internal topics are hidden" do
      let(:topic_name) { "__#{generate_topic_name}" }

      before do
        setup_topic
        get "topics/#{topic_name}/distribution/edit"
      end

      it { assert_equal(404, status) }
    end

    context "when the topic is internal and internal topics are visible" do
      let(:topic_name) { "__#{generate_topic_name}" }

      before do
        Karafka::Web.config.ui.visibility.stubs(:internal_topics).returns(true)

        setup_topic
        get "topics/#{topic_name}/distribution/edit"
      end

      it do
        assert_ok
        assert_body(topic_name)
      end
    end

    context "when topics management feature is enabled" do
      before do
        setup_topic
        get "topics/#{topic_name}/distribution/edit"
      end

      it "renders partition increase form with all required elements" do
        assert_ok
        assert_body(breadcrumbs)
        assert_title("Increase Partitions of Topic #{topic_name}")
        refute_body(pagination)

        # Current state
        assert_body("Current Partitions:")
        assert_body("3") # Current partition count

        # Form elements
        assert_body('method="post"')
        assert_body('name="_method" value="put"')
        assert_body('name="partition_count"')
        assert_body('min="2"') # Current + 1
        assert_body("Must be greater than current partition count")
        assert_body("Increase Partitions")
        assert_body("Cancel")

        # Warnings
        assert_body("Partition Update Warning")
        assert_body("Increasing partitions is a one-way operation")
        assert_body("Adding partitions affects message ordering")
        assert_body("Changes may take several minutes to be visible")

        # Hints
        assert_body("Before Increasing Partitions")
        assert_body("Ensure all consumers support dynamic partition detection")
        assert_body("Consider increasing partitions during low-traffic periods")
      end
    end

    context "when topics management feature is not enabled" do
      before do
        Karafka::Web.config.ui.topics.management.active = false
        get "topics/#{topic_name}/distribution/edit"
      end

      it "returns unauthorized status" do
        refute(response.ok?)
        assert_equal(403, status)
      end
    end

    context "when topic does not exist" do
      before { get "topics/non-existent-topic/distribution/edit" }

      it "returns not found status" do
        assert_equal(404, status)
      end
    end
  end

  describe "#update" do
    let(:topic_name) { generate_topic_name }
    let(:setup_topic) { create_topic(topic_name: topic_name) }
    let(:new_partition_count) { 5 }
    let(:default_params) do
      {
        partition_count: new_partition_count
      }
    end

    context "when topics management feature is enabled" do
      context "when update succeeds" do
        before do
          setup_topic
          put "topics/#{topic_name}/distribution", default_params
        end

        it "increases partitions and redirects with success message" do
          assert_equal(302, response.status)
          assert(response.location.end_with?("/topics/#{topic_name}/distribution"))
          assert_includes(flash[:success], "Topic #{topic_name} repartitioning to #{new_partition_count} partitions")

          sleep(1)

          updated_topic = Karafka::Web::Pro::Ui::Models::Cluster::Topic.find(topic_name)

          assert_equal(new_partition_count, updated_topic.partition_count)
        end
      end

      context "with invalid partition count" do
        context "when partition count is equal to current" do
          before do
            setup_topic
            put "topics/#{topic_name}/distribution", partition_count: 1
          end

          it "renders edit form" do
            assert_ok
            assert_body("Topic")
            assert_body("Increase Partitions")
            assert_body("partition_count: must be greater than the current partition count")
          end
        end

        context "when partition count is too high" do
          before do
            setup_topic
            put "topics/#{topic_name}/distribution", partition_count: 1_000_000
          end

          it "renders edit form with error" do
            assert_ok
            assert_body("Topic")
            assert_body("Increase Partitions")
            assert_body("new_total_cnt")
          end
        end

        context "when partition count is not positive" do
          before do
            setup_topic
            put "topics/#{topic_name}/distribution", partition_count: 0
          end

          it "renders the edit form with a validation error and does not repartition" do
            assert_ok
            assert_body("Increase Partitions")
            assert_body("Please Correct the Following Errors")
            assert_body("partition_count: must be an integer that is 1 or greater")
          end
        end

        context "when partition count contains invalid UTF-8 bytes" do
          before do
            setup_topic
            Karafka::Admin.expects(:create_partitions).never

            put "topics/#{topic_name}/distribution", partition_count: (+"5\xFF").force_encoding("UTF-8")
          end

          it "refuses the request with the 400 page and does not repartition" do
            assert_equal(400, last_response.status)
            assert_body("Bad request.")
          end
        end
      end
    end

    context "when topics management feature is not enabled" do
      before do
        Karafka::Web.config.ui.topics.management.active = false
        put "topics/#{topic_name}/distribution", default_params
      end

      it "returns unauthorized status" do
        refute(response.ok?)
        assert_equal(403, status)
      end
    end

    context "when topic does not exist" do
      before { put "topics/non-existent-topic/distribution", default_params }

      it "returns not found status" do
        assert_equal(404, status)
      end
    end
  end

  describe "routes with a topic name that is not a valid Kafka topic name" do
    before do
      Karafka::Admin.expects(:topic_info).never
      Karafka::Admin.expects(:read_watermark_offsets).never
      Karafka::Admin.expects(:read_topic).never
    end

    ["a" * 513, "a" * 250, "a%20b"].each do |invalid|
      context "when getting topics/an invalid topic/distribution" do
        before { get "topics/#{invalid}/distribution" }

        it { assert_equal(404, response.status) }
      end
    end
  end
end
