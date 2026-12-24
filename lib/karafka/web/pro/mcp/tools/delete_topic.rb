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
          # Deletes a topic, as the Web UI topic delete action
          class DeleteTopic < TopicChange
            tool(
              "karafka_delete_topic",
              <<~TEXT.tr("\n", " ").strip,
                Deletes a topic with all its messages. It cannot be undone. Call it with dry_run
                first. Then pass the partition count it returned as expected_partition_count.
              TEXT
              contract: Contracts::Topic.new,
              operation: :delete_topic,
              destructive: true,
              idempotent: true,
              properties: {
                topic_name: { type: "string", description: "Name of the topic to delete" },
                expected_partition_count: {
                  type: "integer",
                  minimum: 1,
                  description: "Partition count the topic has, as a dry run or karafka_topics " \
                    "returned it. Required unless dry_run is true"
                },
                dry_run: DRY_RUN
              },
              required: %w[topic_name]
            )

            # @return [Array(String, String)] Web UI request of the matching action
            def ui_request
              ["DELETE", "/topics/#{topic_name}"]
            end

            private

            # @return [Hash] deleted topic, or the one that would be
            def fetch
              partition_count = current.partition_count

              if dry_run?
                return {
                  dry_run: true,
                  deleted: false,
                  topic_name: topic_name,
                  partition_count: partition_count,
                  message_count: message_count(partition_count)
                }
              end

              expected = @arguments.fetch(:expected_partition_count)

              unless expected == partition_count
                raise Errors::Mcp::ChangeRefusedError, "Topic #{topic_name} has #{partition_count} " \
                  "partitions and not #{expected}: check that it is the topic to delete"
              end

              ::Karafka::Admin.delete_topic(topic_name)

              { deleted: true, topic_name: topic_name, partition_count: partition_count }
            end

            # @param partition_count [Integer]
            # @return [Integer] offsets the topic holds. With compaction or transactions it holds
            #   fewer messages
            def message_count(partition_count)
              Web::Ui::Lib::Admin
                .read_watermark_offsets(topic_name => (0...partition_count).to_a)
                .fetch(topic_name)
                .each_value
                .sum { |low, high| high - low }
            end
          end
        end
      end
    end
  end
end
