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
          # Counts the messages of the partitions where a consumer group has no committed offset.
          # Kafka gives such partitions a lag of -1, which looks like no lag at all, although the
          # whole partition can wait for the consumers
          module NeverCommitted
            private

            # @param topics_partitions [Hash{String => Array<Integer>}] partitions without a
            #   committed offset per topic
            # @return [Hash{String => Hash{Integer => Integer}}] messages Kafka keeps in each of
            #   those partitions. All are read in one batch, and none when there is nothing to read
            def retained_messages(topics_partitions)
              topics_partitions = topics_partitions.reject { |_, ids| ids.empty? }

              return {} if topics_partitions.empty?

              Web::Ui::Lib::Admin
                .read_watermark_offsets(topics_partitions)
                .transform_values { |ids| ids.transform_values { |low, high| high - low } }
            end

            # @param lag [Integer] lag, -1 when there is no committed offset
            # @param never_committed_messages [Integer]
            # @return [Integer] messages that may wait for the consumers, to sort by
            def backlog(lag, never_committed_messages)
              [lag, 0].max + never_committed_messages
            end
          end
        end
      end
    end
  end
end
