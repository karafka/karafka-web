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
          # Messages with the Pro reading flows, such as reading a page of all the topic partitions
          class Message < Web::Ui::Models::Message
            # How many times we look further back for the most recent message of a partition
            RECENT_LOOKUPS = 10

            private_constant :RECENT_LOOKUPS

            class << self
              # Fetches requested `page_count` number of Kafka messages from the topic partitions
              # and merges the results. Ensures, that pagination works as expected.
              #
              # @param topic_id [String]
              # @param partitions_ids [Array<Integer>] for which of the partitions we want to
              #   get the data
              # @param page [Integer] which page we want to get
              # @param watermark_offsets [Hash{Integer => Array<Integer>}] low and high watermark
              #   offsets of at least the requested partitions. Read from Kafka when not provided
              # @return [Array<Array, Boolean>] page messages and info if the requested partitions
              #   have more data on their next page
              def topic_page(
                topic_id,
                partitions_ids,
                page,
                watermark_offsets: watermark_offsets(topic_id, partitions_ids)
              )
                offsets = watermark_offsets.slice(*partitions_ids)

                # Count number of elements we have in each partition
                # This assumes linear presence until low. If not, gaps will be filled like we fill
                # for per partition view
                counts = offsets.values.map { |low, high| high - low }

                # Establish initial offsets for the iterator (where to start) per partition
                # We do not use the negative lookup iterator because we already can compute starting
                # offsets. This saves a lot of calls to Kafka
                ranges = Sets.call(counts, page).to_h do |partition_position, partition_range|
                  partition_id = partitions_ids.to_a[partition_position]
                  high = offsets.fetch(partition_id).last

                  lowest = high - partition_range.last - 1
                  # We -1 because high watermark offset is the next incoming offset and not the last
                  # one in the topic partition
                  highest = high - partition_range.first - 1

                  # This range represents offsets we want to fetch
                  [partition_id, lowest..highest]
                end

                # We start on our topic from the lowest offset for each expected partition
                iterator = ::Karafka::Pro::Iterator.new(
                  { topic_id => ranges.transform_values(&:first) }
                )

                # Build the aggregated representation for each partition messages, so we can start
                # with assumption that all the topics are fully compacted. Then we can nicely
                # replace compacted `false` data with real messages, effectively ensuring that the
                # gaps are filled with `false` out-of-the-box
                aggregated = Hash.new { |h, k| h[k] = {} }

                # We initialize the hash so we have a constant ascending order based on the
                # partition number
                partitions_ids.each { |i| aggregated[i] }

                # We prefill all the potential offsets for each partition, so in case they were
                # compacted, we get a continuous flow
                ranges.each do |partition, range|
                  partition_aggr = aggregated[partition]
                  range.each { |i| partition_aggr[i] = [partition, i] }
                end

                # Iterate over all partitions and collect data
                iterator.each do |message|
                  range = ranges[message.partition]

                  # Do not fetch more data from a partition for which we got last message from the
                  # expected offsets
                  # When all partitions are stopped, we will stop operations. This drastically
                  # improves performance because we no longer have to poll nils
                  iterator.stop_current_partition if message.offset >= range.last

                  partition = aggregated[message.partition]
                  partition[message.offset] = message
                end

                [
                  aggregated.values.sum([]) { |partition| partition.values.reverse },
                  !Sets.call(counts, page + 1).empty?
                ]
              end

              # Finds the most recent (by timestamp) message out of the given partitions
              #
              # @param topic_id [String]
              # @param partitions_ids [Array<Integer>, Range<Integer>] partitions we look in
              # @return [Karafka::Messages::Message, nil] most recent message or nil if none was
              #   found. On equal timestamps the lowest partition and its highest offset win.
              #
              # @note Transaction markers and compacted offsets are not messages, so the end of a
              #   partition may have none. In such partitions we look further back, up to a limit
              #   that prevents us from scanning whole partitions.
              def recent(topic_id, partitions_ids)
                pending = watermark_offsets(topic_id, partitions_ids)
                lookback = [per_page / partitions_ids.size, 1].max
                found = {}

                RECENT_LOOKUPS.times do
                  pending = pending.reject { |id, (low, high)| found.key?(id) || low == high }

                  break if pending.empty?

                  starts = pending.to_h { |id, (low, high)| [id, [high - lookback, low].max] }

                  ::Karafka::Pro::Iterator.new({ topic_id => starts }).each do |message, iterator|
                    partition_id = message.partition
                    newest = found[partition_id]

                    if newest.nil? || message.timestamp >= newest.timestamp
                      found[partition_id] = message
                    end

                    # There are no messages between this offset and the high watermark offset, so
                    # without stopping here we would wait for the end of the partition
                    next if message.offset < pending.fetch(partition_id).last - 1

                    iterator.stop_current_partition
                  end

                  # Next time look only at the offsets before the ones we have just checked
                  pending = pending.to_h { |id, (low, _)| [id, [low, starts.fetch(id)]] }
                  lookback *= 2
                end

                found.values.max_by { |message| [message.timestamp, -message.partition] }
              end

              # @param topic_id [String]
              # @param partitions_ids [Array<Integer>, Range<Integer>]
              # @return [Hash{Integer => Array<Integer>}] low and high watermark offsets of each of
              #   the partitions
              def watermark_offsets(topic_id, partitions_ids)
                Web::Ui::Lib::Admin
                  .read_watermark_offsets(topic_id => partitions_ids.to_a)
                  .fetch(topic_id)
              end
            end
          end
        end
      end
    end
  end
end
