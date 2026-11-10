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
  describe ".all" do
    let(:result) { described_class.all }

    before do
      Karafka::Admin.stubs(:read_lags_with_offsets).returns(
        "zeta" => {
          "orders" => { 1 => { lag: 5, offset: 10 } }
        },
        "alpha" => {
          "visits" => { 0 => { lag: 1, offset: 2 } },
          "default" => { 0 => { lag: 3, offset: 4 } }
        }
      )
    end

    it "expect to remap raw results into id/lag/stored_offset partition hashes" do
      assert_equal([{ id: 1, lag: 5, stored_offset: 10 }], result["zeta"]["orders"])
    end

    it "expect consumer groups and their topics to be alphabetically ordered" do
      assert_equal(%w[alpha zeta], result.keys)
      assert_equal(%w[default visits], result["alpha"].keys)
    end

    context "when Kafka reports a topic's partitions out of order" do
      before do
        Karafka::Admin.stubs(:read_lags_with_offsets).returns(
          "alpha" => {
            "orders" => {
              2 => { lag: 30, offset: 300 },
              0 => { lag: 10, offset: 100 },
              10 => { lag: 40, offset: 400 },
              1 => { lag: 20, offset: 200 }
            }
          }
        )
      end

      it "expect partitions to be ordered by id" do
        assert_equal([0, 1, 2, 10], result["alpha"]["orders"].map { |partition| partition[:id] })
      end

      # The report-based tree keeps partitions in an id-keyed Hash, but this lens keeps them in an
      # Array that ClusterLagsAggregation and the partitions controller both consume - so ordering
      # must not change the shape.
      it "expect partitions to remain an array of id/lag/stored_offset hashes" do
        partitions = result["alpha"]["orders"]

        assert_instance_of(Array, partitions)
        assert_equal({ id: 0, lag: 10, stored_offset: 100 }, partitions.first)
      end
    end

    context "when a consumer group has committed offsets for topics outside the routing" do
      let(:consumer_group_id) { "it-cluster-lags-#{SecureRandom.uuid}" }
      let(:routed_topic) { create_topic }
      let(:inactive_topic) { create_topic }
      let(:outside_topic) { create_topic(partitions: 2) }
      let(:uncommitted_topic) { create_topic }
      let(:consumer_group) { result.fetch(consumer_group_id) }

      before do
        Karafka::Admin.unstub(:read_lags_with_offsets)

        produce_many(outside_topic, Array.new(10) { SecureRandom.uuid }, partition: 0)
        produce_many(uncommitted_topic, Array.new(10) { SecureRandom.uuid })

        group = consumer_group_id
        active_topic_name = routed_topic
        inactive_topic_name = inactive_topic
        draw_routes do
          consumer_group group do
            topic active_topic_name do
              consumer Karafka::BaseConsumer
            end

            topic inactive_topic_name do
              active(false)
            end
          end
        end

        Karafka::Admin.seek_consumer_group(consumer_group_id, outside_topic => { 0 => 4 })
      end

      context "when cluster lags are limited to active topics" do
        it "expect only the active routed topics" do
          assert_equal([routed_topic], consumer_group.keys)
        end
      end

      context "when cluster lags are not limited to active topics" do
        before do
          Karafka::Web.config.ui.visibility.stubs(:active_topics_cluster_lags_only).returns(false)
        end

        it "expect the routed topics and the topics with committed offsets" do
          assert_equal(
            [routed_topic, inactive_topic, outside_topic].sort,
            consumer_group.keys
          )
        end

        it "expect the lags and offsets of the topics outside the routing" do
          assert_equal(
            [{ id: 0, lag: 6, stored_offset: 4 }, { id: 1, lag: -1, stored_offset: -1 }],
            consumer_group.fetch(outside_topic)
          )
        end

        it "expect no topics outside the routing without committed offsets" do
          refute_includes(consumer_group.keys, uncommitted_topic)
        end
      end
    end
  end

  describe ".partition" do
    it "expect to remap the Kafka lag and offset into id/lag/stored_offset" do
      assert_equal(
        { id: 3, lag: 7, stored_offset: 12 },
        described_class.partition(3, { lag: 7, offset: 12 })
      )
    end
  end
end
