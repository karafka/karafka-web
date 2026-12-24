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
          # Per-topic lags read from Kafka and not from the consumers reports, as on the Web UI
          # Health cluster lags page
          class ClusterLags < Base
            include Listing
            include NeverCommitted

            tool(
              "karafka_cluster_lags",
              <<~TEXT.tr("\n", " ").strip,
                Finds which topics lag according to Kafka itself, one row per consumer group and topic,
                worst total lag first. It compares the committed offsets with the end of the partitions, so
                it works also when no consumers run or report. It is slower than karafka_health and knows
                nothing about pauses. Lags are in messages and cover only the partitions with a committed
                offset: -1 means there are none. never_committed_partitions counts the others and
                never_committed_messages the messages they hold: all of them wait when the consumer starts
                from the earliest offset, none when from the latest. Both count for the order.
                Next: karafka_partitions for the partitions of one topic.
              TEXT
              contract: Contracts::GroupTopics.new,
              properties: GROUP_TOPICS_PROPERTIES
            )

            # @return [Array(String, String)] Web UI request of the matching page
            def ui_request
              ["GET", "/health/cluster_lags"]
            end

            private

            # @return [Hash] cluster lags data
            def fetch
              lags = Ui::Models::Cluster::Lags.all.flat_map do |consumer_group_id, topics|
                topics
                  .select { |name, _| listed?(consumer_group_id, name) }
                  .map { |name, partitions| [consumer_group_id, name, partitions] }
              end

              # Many consumer groups can have no offsets in the same topic, so we read it once
              retained = retained_messages(
                lags
                  .group_by { |_, name, _| name }
                  .transform_values { |rows| rows.flat_map { |row| never_committed(row.last) }.uniq }
              )

              rows = lags.map do |consumer_group_id, name, partitions|
                row(consumer_group_id, name, partitions, retained.fetch(name, {}))
              end

              list(
                :topics,
                rows.sort_by { |row| -backlog(*row.values_at(:total_lag, :never_committed_messages)) }
              )
            end

            # @param partitions [Array<Hash>] partitions with their `:id` and `:stored_offset`
            # @return [Array<Integer>] ids of the partitions without a committed offset
            def never_committed(partitions)
              partitions.select { |partition| partition[:stored_offset].negative? }.map { |partition| partition[:id] }
            end

            # @param consumer_group_id [String]
            # @param topic_name [String]
            # @param partitions [Array<Hash>] partitions of the topic with their lags
            # @param retained [Hash{Integer => Integer}] messages of the partitions without a
            #   committed offset
            # @return [Hash] lag of one consumer group topic
            def row(consumer_group_id, topic_name, partitions, retained)
              topic = Ui::Models::Health::AggregatedClusterTopic.new(topic_name, partitions)
              missing = never_committed(partitions)

              {
                consumer_group_id: consumer_group_id,
                topic_name: topic_name,
                total_lag: topic.total_lag,
                max_lag: topic.max_lag,
                max_lag_partition: topic.max_lag_partition_id,
                avg_lag: topic.avg_lag,
                partition_count: topic.partitions_count,
                never_committed_partitions: missing.size,
                never_committed_messages: missing.sum { |id| retained.fetch(id) }
              }
            end
          end
        end
      end
    end
  end
end
