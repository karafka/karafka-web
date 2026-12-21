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
              # @return [Array<Hash>] partitions with their `:topic_name`, `:id`, `:stored_offset`
              #   and `:new_offset`
              attr_reader :partitions

              # @param group_id [String] id of the consumer group whose offsets would be reset
              # @param partitions [Array<Hash>] committed offsets to reset, as
              #   `ConsumerGroup#offsets` returns them
              # @param offset_type [String] `earliest`, `latest`, `timestamp` or `offset`
              # @param value [Integer, nil] timestamp in ms for the `timestamp` offset type or
              #   offset for the `offset` one
              def initialize(group_id, partitions, offset_type, value)
                @group_id = group_id
                @offset_type = offset_type
                @value = value
                @partitions = partitions.map { |partition| partition.slice(:topic_name, :id, :stored_offset) }

                resolve
              end

              # Moves the committed offsets to the planned position. A timestamp reset commits the
              # offsets this plan resolved, so Karafka does not look the timestamp up again.
              #
              # @raise [Karafka::Errors::ConsumerGroupNotEmptyError] when the consumer group has
              #   members
              def apply
                seek = Hash.new { |hash, key| hash[key] = {} }

                @partitions.each do |partition|
                  seek[partition[:topic_name]][partition[:id]] = case @offset_type
                  when "timestamp" then partition[:new_offset]
                  when "offset" then @value
                  else @offset_type
                  end
                end

                ::Karafka::Admin.seek_consumer_group(@group_id, seek)
              end

              private

              # Resolves the new offset of each partition the way Kafka resolves the position
              def resolve
                return if @partitions.empty?

                watermarks = ::Karafka::Admin.read_watermark_offsets(partitions_by_topic)
                times = (@offset_type == "timestamp") ? read_times : {}

                @partitions.each do |partition|
                  low, high = watermarks.fetch(partition[:topic_name]).fetch(partition[:id])

                  partition[:new_offset] = case @offset_type
                  when "earliest" then low
                  when "latest" then high
                  when "offset" then @value
                  else
                    # A timestamp after the last message resolves to the high watermark
                    time_offset = times.dig(partition[:topic_name], partition[:id])
                    (time_offset.nil? || time_offset.negative?) ? high : time_offset
                  end
                end
              end

              # @return [Hash{String => Hash{Integer => Integer}}] offsets of the first messages
              #   produced at or after the reset timestamp
              def read_times
                specs = partitions_by_topic.transform_values do |ids|
                  ids.map { |id| { partition: id, offset: @value } }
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
