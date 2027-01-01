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
            # How many times we look for the most recent message of a partition, each time further
            # back
            RECENT_LOOKUPS = 4

            # How many times further back we look each time
            RECENT_LOOKBACK_GROWTH = 8

            # How many times more partitions we check in each next read
            RECENT_BATCH_GROWTH = 4

            private_constant :RECENT_LOOKUPS, :RECENT_LOOKBACK_GROWTH, :RECENT_BATCH_GROWTH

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
                watermark_offsets: Web::Ui::Lib::Admin
                  .read_watermark_offsets(topic_id => partitions_ids.to_a)
                  .fetch(topic_id)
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

                  # When the last expected offset has no message (compacted or a transaction
                  # marker), we get the next one, that belongs to the previous page
                  next if message.offset > range.last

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
              #   that prevents us from scanning whole partitions. We never look further back in a
              #   partition once it gave us a message, even if an older one has a later timestamp.
              #
              # @note Reading a message from each partition is expensive when there are many of them
              #   or the messages are big. We read a few partitions first and then only those that
              #   have anything newer than what we already found.
              def recent(topic_id, partitions_ids)
                Web::Ui::Lib::Admin.with_offsets_reader(topic_id) do |reader|
                  # Offsets of an open transaction cannot be read until it ends, so reading them
                  # would block us until then
                  pending = read_watermark_offsets(
                    reader,
                    partitions_ids,
                    isolation_level: ::Karafka::Admin::IsolationLevels::READ_COMMITTED
                  )
                  lookbacks = Hash.new([per_page / partitions_ids.size, 2].max)
                  lookups = Hash.new(0)
                  batch_size = per_page
                  newest = nil

                  loop do
                    pending = pending.reject do |id, (low, high)|
                      low == high || lookups[id] >= RECENT_LOOKUPS
                    end

                    pending = newer_partitions(reader, pending, newest) if newest

                    break if pending.empty?

                    # Partitions are often written in order, so we spread the ones we check first
                    step = (pending.size / batch_size.to_f).ceil
                    batch = pending.keys.reverse.each_slice(step).map(&:first)

                    starts = batch.to_h do |id|
                      low, high = pending.fetch(id)
                      [id, [high - lookbacks[id], low].max]
                    end

                    lasts = batch.to_h { |id| [id, pending.fetch(id).last - 1] }

                    each_message(topic_id, starts, lasts) do |message|
                      pending.delete(message.partition)
                      newest = message if newest.nil? || newer?(message, newest)
                    end

                    # Next time look only at the offsets before the ones we have just checked
                    pending.each_key do |id|
                      next unless starts.key?(id)

                      pending[id] = [pending.fetch(id).first, starts.fetch(id)]
                      lookbacks[id] *= RECENT_LOOKBACK_GROWTH
                      lookups[id] += 1
                    end

                    batch_size *= RECENT_BATCH_GROWTH
                  end

                  newest
                end
              end

              # @param topic_id [String]
              # @param partitions_ids [Array<Integer>, Range<Integer>]
              # @return [Hash{Integer => Array<Integer>}] low and high watermark offsets of each of
              #   the partitions
              def watermark_offsets(topic_id, partitions_ids)
                Web::Ui::Lib::Admin.with_offsets_reader(topic_id) do |reader|
                  read_watermark_offsets(reader, partitions_ids)
                end
              end

              private

              # @param reader [Proc] offsets reader
              # @param partitions_ids [Array<Integer>, Range<Integer>]
              # @param isolation_level [Integer, nil] `READ_COMMITTED` to get the last stable
              #   offsets as the high ones
              # @return [Hash{Integer => Array<Integer>}] low and high watermark offsets
              def read_watermark_offsets(reader, partitions_ids, isolation_level: nil)
                lows = reader.call(partitions_ids.to_h { |id| [id, :earliest] })
                highs = reader.call(partitions_ids.to_h { |id| [id, :latest] }, isolation_level)

                partitions_ids.to_h { |id| [id, [lows.fetch(id), highs.fetch(id)]] }
              end

              # @param reader [Proc] offsets reader
              # @param pending [Hash{Integer => Array<Integer>}] partitions with their low and high
              #   offsets between which we did not look yet
              # @param newest [Karafka::Messages::Message] newest message found so far
              # @return [Hash{Integer => Array<Integer>}] partitions that may have a newer message
              #   between those offsets
              def newer_partitions(reader, pending, newest)
                timestamp = (newest.timestamp.to_f * 1_000).round

                specs = pending.keys.to_h do |id|
                  [id, (id < newest.partition) ? timestamp : timestamp + 1]
                end

                offsets = reader.call(specs)

                # The first newer offset may be past the high one when there are live writes
                pending.select do |id, (_, high)|
                  offset = offsets.fetch(id)
                  !offset.negative? && offset < high
                end
              end

              # @param message [Karafka::Messages::Message]
              # @param newest [Karafka::Messages::Message] newest message found so far
              # @return [Boolean] should the message replace the newest one
              def newer?(message, newest)
                order = [message.timestamp, -message.partition, message.offset]

                (order <=> [newest.timestamp, -newest.partition, newest.offset]).positive?
              end

              # Reads messages between the given offsets
              #
              # @param topic_id [String]
              # @param starts [Hash{Integer => Integer}] partitions with their first offsets
              # @param lasts [Hash{Integer => Integer}] partitions with their last offsets
              # @yieldparam message [Karafka::Messages::Message] each of the read messages
              def each_message(topic_id, starts, lasts)
                # We read only what is already there, so when a partition ends with offsets without
                # messages, there is nothing worth waiting for on the broker
                settings = Web::Config::DefaultsInjector.call(
                  { "auto.offset.reset": "beginning", "fetch.wait.max.ms": 10 }
                )

                ::Karafka::Pro::Iterator.new(
                  { topic_id => starts }, settings: settings
                ).each do |message, iterator|
                  yield(message)

                  # Nothing after this offset is of interest, so without stopping here we would
                  # wait for the end of the partition
                  next if message.offset < lasts.fetch(message.partition)

                  iterator.stop_current_partition
                end
              end
            end
          end
        end
      end
    end
  end
end
