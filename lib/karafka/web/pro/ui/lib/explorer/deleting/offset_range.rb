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
      module Ui
        module Lib
          module Explorer
            # Deleting the messages of a partition below an offset
            module Deleting
              # Offsets that deleting the messages below an offset would remove. Shared by the Web
              # UI Explorer delete action and the matching MCP tool
              #
              # @note `count` is the number of offsets, so an upper bound of messages: transaction
              #   control records and compacted gaps take offsets too
              class OffsetRange
                # @return [Integer] low watermark of the partition
                attr_reader :low

                # @return [Integer] high watermark of the partition
                attr_reader :high

                # @return [Integer] offsets below the given offset that would be removed
                attr_reader :count

                # @param topic_name [String]
                # @param partition [Integer]
                # @param offset [Integer] messages below this offset would be deleted
                def initialize(topic_name, partition, offset)
                  @offset = offset
                  @low, @high = Web::Ui::Lib::Admin.read_watermark_offsets(topic_name, partition)
                  @count = [offset - @low, 0].max
                end

                # @return [Boolean] is the offset above the high watermark. Kafka rejects deleting
                #   above it
                def past_end?
                  @offset > @high
                end
              end
            end
          end
        end
      end
    end
  end
end
