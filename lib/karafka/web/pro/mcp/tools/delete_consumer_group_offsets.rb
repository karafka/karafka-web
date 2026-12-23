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
          # Deletes the committed offsets of a consumer group for a topic, as the Web UI Delete
          # Offsets action
          class DeleteConsumerGroupOffsets < Base
            tool(
              "karafka_delete_consumer_group_offsets",
              <<~TEXT.tr("\n", " ").strip,
                Deletes the committed offsets of a consumer group for one topic. The group then
                starts from its initial offset (earliest or latest), so it can process everything
                again or skip messages. Kafka refuses it while the group consumes the topic, which
                the dry run does not check. It cannot be undone. Call it with dry_run first.
              TEXT
              contract: Contracts::ConsumerGroupTopic.new,
              operation: :reset_offsets,
              destructive: true,
              idempotent: true,
              properties: {
                consumer_group_id: { type: "string", description: "Id of the consumer group" },
                topic_name: { type: "string", description: "Topic of the offsets to delete" },
                dry_run: DRY_RUN.merge(
                  description: "Return the offsets that would be deleted, without deleting them. " \
                    "It does not check whether the group consumes the topic"
                )
              },
              required: %w[consumer_group_id topic_name]
            )

            # The consumer groups policy must allow it, as for the Web UI action
            def authorize!
              policy = ::Karafka::Web.config.ui.policies.consumer_groups

              return if policy.delete_offsets?(consumer_group_id, topic_name)

              deny!("The consumer groups policy denies deleting these offsets")
            end

            # @return [Array<String>] the topic of the deleted offsets
            def topics
              [topic_name]
            end

            # @return [Array(String, String)] Web UI request of the matching action
            def ui_request
              group = URI.encode_uri_component(consumer_group_id)

              ["DELETE", "/health/consumer_groups/#{group}/topics/#{topic_name}/delete"]
            end

            private

            # @return [Hash] deleted offsets, or the ones that would be
            def fetch
              offsets = Ui::Lib::Health::Offsets.new(consumer_group_id, topic_name)
              partitions = committed(offsets)

              details = {
                consumer_group_id: consumer_group_id,
                topic_name: topic_name,
                partitions: partitions.map do |partition_id, partition|
                  { partition: partition_id, offset: partition.fetch(:offset), lag: partition.fetch(:lag) }
                end
              }

              return { dry_run: true, deleted: false }.merge(details) if dry_run?

              begin
                offsets.delete
              rescue ::Karafka::Errors::ConsumerGroupSubscribedToTopicError
                raise Errors::Mcp::ChangeRefusedError, "Consumer group #{consumer_group_id} " \
                  "consumes #{topic_name}: stop its consumers first"
              end

              { deleted: true }.merge(details)
            end

            # @param offsets [Ui::Lib::Health::Offsets]
            # @return [Hash{Integer => Hash}] committed offset and lag per partition
            # @raise [Errors::Mcp::NoDataError] when the group or the topic does not exist
            def committed(offsets)
              ensure_group!(offsets)

              offsets.partitions
            rescue Errors::Ui::NotFoundError
              raise Errors::Mcp::NoDataError, "Topic #{topic_name} does not exist"
            end

            # @param offsets [Ui::Lib::Health::Offsets]
            # @raise [Errors::Mcp::NoDataError] when Kafka does not list the group
            def ensure_group!(offsets)
              offsets.kafka_group_id
            rescue Errors::Ui::NotFoundError
              raise Errors::Mcp::NoDataError, "Consumer group #{consumer_group_id} does not exist"
            end

            # @return [String]
            def consumer_group_id
              @arguments.fetch(:consumer_group_id)
            end

            # @return [String]
            def topic_name
              @arguments.fetch(:topic_name)
            end
          end
        end
      end
    end
  end
end
