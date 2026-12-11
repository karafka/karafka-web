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
        module Models
          module Cluster
            # Plan of a consumer group committed offsets reset. It resolves the position each
            # partition would be moved to, so the change can be previewed before it is applied.
            class OffsetsReset
              # Positions the offsets can be reset to
              POSITIONS = %w[earliest latest time offset].freeze

              # @return [Array<Hash>] partitions with their `:topic_name`, `:id`, `:stored_offset`
              #   and `:new_offset`
              attr_reader :partitions

              # @param group_id [String] id of the consumer group whose offsets would be reset
              # @param partitions [Array<Hash>] committed offsets to reset, as
              #   `ConsumerGroup#offsets` returns them
              # @param position [String] one of `POSITIONS`
              # @param value [Time, Integer, nil] time or offset for the `time` and `offset`
              #   positions
              def initialize(group_id, partitions, position, value)
                @group_id = group_id
                @position = position
                @value = value
                @partitions = partitions.map { |partition| partition.slice(:topic_name, :id, :stored_offset) }

                resolve
              end

              # Moves the committed offsets to the planned position
              #
              # @raise [Karafka::Errors::ConsumerGroupNotEmptyError] when the consumer group has
              #   members
              def apply
                target = seek_target

                seek = Hash.new { |hash, key| hash[key] = {} }

                @partitions.each do |partition|
                  seek[partition[:topic_name]][partition[:id]] = target
                end

                ::Karafka::Admin.seek_consumer_group(@group_id, seek)
              end

              private

              # @return [String, Time, Integer] position as `Karafka::Admin.seek_consumer_group`
              #   accepts it
              def seek_target
                case @position
                when "time", "offset" then @value
                else @position
                end
              end

              # Resolves the new offset of each partition the way Kafka resolves the position
              def resolve
                return if @partitions.empty?

                watermarks = ::Karafka::Admin.read_watermark_offsets(partitions_by_topic)
                times = (@position == "time") ? read_times : {}

                @partitions.each do |partition|
                  low, high = watermarks.fetch(partition[:topic_name]).fetch(partition[:id])

                  partition[:new_offset] = case @position
                  when "earliest" then low
                  when "latest" then high
                  when "offset" then @value
                  else
                    # A time after the last message resolves to the high watermark
                    time_offset = times.dig(partition[:topic_name], partition[:id])
                    (time_offset.nil? || time_offset.negative?) ? high : time_offset
                  end
                end
              end

              # @return [Hash{String => Hash{Integer => Integer}}] offsets of the first messages
              #   produced at or after the reset time
              def read_times
                timestamp = (@value.to_f * 1_000).to_i

                specs = partitions_by_topic.transform_values do |ids|
                  ids.map { |id| { partition: id, offset: timestamp } }
                end

                ::Karafka::Admin
                  .read_partition_offsets(specs)
                  .each_with_object({}) do |result, acc|
                    (acc[result[:topic]] ||= {})[result[:partition]] = result[:offset]
                  end
              end

              # @return [Hash{String => Array<Integer>}] partitions ids per topic
              def partitions_by_topic
                @partitions
                  .group_by { |partition| partition[:topic_name] }
                  .transform_values { |partitions| partitions.map { |partition| partition[:id] } }
              end
            end
          end
        end
      end
    end
  end
end
