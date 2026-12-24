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
          # Partitions of one topic in a consumer group, with what Kafka knows and what the
          # consumers report
          class Partitions < Base
            include Listing
            include NeverCommitted

            tool(
              "karafka_partitions",
              <<~TEXT.tr("\n", " ").strip,
                Shows each partition of one topic in a consumer group, worst lag first: lag and
                committed_offset from Kafka and, in consumer, what the process that consumes it reports. A
                consumer of null means that no running process reports the partition. Use it to find the
                stuck partition and its process, the partition to pause or resume and the offsets for a
                seek. Lags are in messages, times in milliseconds. A lag of -1 means the group has no
                committed offset there (it never committed or the offset expired), and
                never_committed_messages then tells how many messages the partition holds: all of them
                wait when the consumer starts from the earliest offset, none when from the latest.
                poll_state other than active means paused.
              TEXT
              contract: Contracts::Partitions.new,
              required: %w[consumer_group_id topic_name],
              properties: {
                consumer_group_id: { type: "string", description: "Id of the consumer group" },
                topic_name: { type: "string", description: "Name of the topic" }
              }.merge(LIMIT_PROPERTIES)
            )

            # @return [Array(String, String)] Web UI request of the matching page
            def ui_request
              group = URI.encode_uri_component(@arguments.fetch(:consumer_group_id))

              ["GET", "/health/topics/#{group}/#{@arguments.fetch(:topic_name)}/overview"]
            end

            private

            # @return [Hash] partitions data
            def fetch
              consumer_group_id = @arguments.fetch(:consumer_group_id)
              topic_name = @arguments.fetch(:topic_name)

              committed = ::Karafka::Admin
                .read_lags_with_offsets({ consumer_group_id => [topic_name] })
                .dig(consumer_group_id, topic_name) || {}
              reported = reported_partitions(consumer_group_id, topic_name)
              ids = committed.keys | reported.keys

              if ids.empty?
                raise Errors::Mcp::NoDataError, "Topic #{topic_name} does not exist. " \
                  "Call karafka_health or karafka_cluster_lags to list the consumer group topics"
              end

              unless known_group?(consumer_group_id, committed, reported)
                raise Errors::Mcp::NoDataError, "Consumer group #{consumer_group_id} does not exist. " \
                  "Call karafka_routing or karafka_cluster_lags to list the consumer groups"
              end

              never_committed = committed.select { |_, details| details.fetch(:offset).negative? }.keys
              retained = retained_messages(topic_name => never_committed).fetch(topic_name, {})

              lso_threshold = Web::Ui::Lib::EffectiveConfig.lso_threshold

              rows = ids.sort.map do |id|
                row(id, committed[id], retained.fetch(id, 0), reported[id], lso_threshold)
              end

              {
                consumer_group_id: consumer_group_id,
                topic_name: topic_name,
                **list(
                  :partitions,
                  rows.sort_by { |row| [-backlog(*row.values_at(:lag, :never_committed_messages)), row[:partition]] }
                )
              }
            end

            # Kafka returns the offsets of a group that does not exist as if it never committed
            # any, so without this check a mistyped id looks like a group that did not start yet
            #
            # @param consumer_group_id [String]
            # @param committed [Hash{Integer => Hash}] offsets and lags from Kafka
            # @param reported [Hash{Integer => Web::Ui::Models::Partition}] partitions from the
            #   consumers reports
            # @return [Boolean] false when no consumer, the routing nor Kafka knows the group
            def known_group?(consumer_group_id, committed, reported)
              return true if reported.any?
              return true if committed.each_value.any? { |details| details.fetch(:offset) >= 0 }
              return true if ::Karafka::App.routes.any? { |group| group.id == consumer_group_id }

              # Kafka describes the groups it does not know as dead
              ::Karafka::Admin
                .describe_consumer_groups([consumer_group_id])
                .any? { |group| group.fetch(:state) != :dead }
            end

            # @param consumer_group_id [String]
            # @param topic_name [String]
            # @return [Hash{Integer => Web::Ui::Models::Partition}] partitions the running consumers
            #   report, none when there are no reports at all
            def reported_partitions(consumer_group_id, topic_name)
              state = Web::Ui::Models::ConsumersState.current

              return {} unless state

              Web::Ui::Models::Health
                .current(state)
                .dig(consumer_group_id, :topics, topic_name, :partitions) || {}
            end

            # @param id [Integer] partition
            # @param committed [Hash, nil] offset and lag from Kafka
            # @param never_committed_messages [Integer] messages of the partition when it has no
            #   committed offset, otherwise 0
            # @param reported [Web::Ui::Models::Partition, nil] partition from the consumers reports
            # @param lso_threshold [Integer] LSO threshold in ms to judge all the partitions with
            # @return [Hash] partition details
            def row(id, committed, never_committed_messages, reported, lso_threshold)
              {
                partition: id,
                lag: committed ? committed.fetch(:lag) : -1,
                committed_offset: committed ? committed.fetch(:offset) : -1,
                never_committed_messages: never_committed_messages,
                consumer: reported && consumer(reported, lso_threshold)
              }
            end

            # @param reported [Web::Ui::Models::Partition]
            # @param lso_threshold [Integer] LSO threshold in ms to judge the partition with
            # @return [Hash] what the process that consumes the partition reports
            def consumer(reported, lso_threshold)
              {
                process_id: reported[:process_id],
                lag: reported.lag_hybrid,
                lag_change: reported.lag_hybrid_d,
                stored_offset: reported.stored_offset,
                end_offset: reported.hi_offset,
                poll_state: reported.poll_state,
                poll_state_change_in_ms: reported.poll_state_ch,
                lso_risk_state: reported.lso_risk_state(lso_threshold),
                last_stable_offset: reported.ls_offset
              }
            end
          end
        end
      end
    end
  end
end
