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

module Karafka
  module Web
    module Pro
      module Mcp
        module Tools
          # Per-topic health from the consumers reports, as on the Web UI Health page
          class Health < Base
            include Listing

            tool(
              "karafka_health",
              <<~TEXT.tr("\n", " ").strip,
                Finds which topics lag, are paused or are stuck, one row per consumer group and topic, worst
                total lag first. It uses the reports of running consumers, so it also knows pauses and
                stuck transactions (lso_risk_state other than active), but it misses topics nobody
                consumes: use karafka_cluster_lags for those. Lags are in messages and -1 means not known
                yet. lag_change is the change between the last two reports: positive means falling behind.
                Next: karafka_partitions for the partitions of one topic.
              TEXT
              contract: Contracts::GroupTopics.new,
              properties: GROUP_TOPICS_PROPERTIES
            )

            # @return [Array(String, String)] Web UI request of the matching page
            def ui_request
              ["GET", "/health/topics"]
            end

            private

            # @return [Hash] health data
            def fetch
              stats = Ui::Models::Health::TopicsAggregation.call(Web::Ui::Models::ConsumersState.current!)

              rows = stats.flat_map do |consumer_group_id, details|
                topics = details[:topics].select { |name, _| listed?(consumer_group_id, name) }

                topics.map { |name, topic| row(consumer_group_id, name, topic, details[:rebalanced_at]) }
              end

              list(:topics, rows.sort_by { |row| -row[:total_lag] })
            end

            # @param consumer_group_id [String]
            # @param topic_name [String]
            # @param topic [Ui::Models::Health::AggregatedTopic]
            # @param rebalanced_at [Float] time of the last rebalance of the consumer group
            # @return [Hash] health of one consumer group topic
            def row(consumer_group_id, topic_name, topic, rebalanced_at)
              {
                consumer_group_id: consumer_group_id,
                topic_name: topic_name,
                total_lag: topic.total_lag,
                lag_change: topic.lag_hybrid_d,
                max_lag: topic.max_lag,
                max_lag_partition: topic.max_lag_partition_id,
                avg_lag: topic.avg_lag,
                lso_risk_state: topic.lso_risk_state,
                paused_partitions: topic.paused_count,
                partition_count: topic.partitions_count,
                partitions_without_data: topic.no_data_count,
                rebalanced_at: rebalanced_at
              }
            end
          end
        end
      end
    end
  end
end
