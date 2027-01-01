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
            module Search
              # Search runner that selects proper matcher, sets the parameters and runs the search
              # We use the Pro Iterator for searching but this runner adds metadata tracking and
              # some other metrics that are useful in the Web UI
              #
              # @note When running a search from latest, we stop when message timestamp is higher
              #   then the time when lookup started. This prevents us from iterating on topics for
              #   an extended time period when there are less messages than the requested amount but
              #   new are coming in real time. It acts as a virtual "eof".
              #
              # @note When running a search from an offset or a timestamp, we stop at the high
              #   watermark offsets from the time when lookup started for the same reason. We cannot
              #   use the message timestamps there, because a producer can set them to any time and
              #   we would skip the messages that follow.
              class Runner
                include Karafka::Core::Helpers::Time

                # Metrics we collect during search for each partition + totals
                METRICS_BASE = {
                  first_message: false,
                  last_message: false,
                  checked: 0,
                  matched: 0
                }.freeze

                # Fields that we use that come from the search query
                # Those fields are aliased here for cleaner code so we don't have to reference them
                # from the hash each time they are needed
                SEARCH_CRITERIA_FIELDS = %i[
                  matcher
                  limit
                  offset
                  offset_type
                  partitions
                  phrase
                  timestamp
                ].freeze

                private_constant :METRICS_BASE, :SEARCH_CRITERIA_FIELDS

                # @param topic [String] topic in which we want to search
                # @param partitions_count [Integer] how many partitions this topic has
                # @param search_criteria [Hash] normalized search criteria
                def initialize(topic, partitions_count, search_criteria)
                  @topic = topic
                  @partitions_count = partitions_count
                  @search_criteria = search_criteria
                  @partitions_stats = Hash.new { |h, k| h[k] = METRICS_BASE.dup }
                  @totals_stats = METRICS_BASE.dup
                  @timeout = Web.config.ui.search.timeout
                  @stop_reason = nil
                  @matched = []
                  @high_offsets = {}
                end

                # Runs the search, collects search statistics and returns the results
                # @return [Array<Array<Karafka::Messages::Message>, Hash>] array with search results
                #   and metadata
                # @note Results are sorted based on the time value.
                def call
                  search_with_stats

                  [
                    # We return most recent results on top
                    @matched.sort_by(&:timestamp).reverse,
                    {
                      totals: @totals_stats,
                      partitions: @partitions_stats,
                      stop_reason: @stop_reason
                    }.freeze
                  ]
                end

                private

                # Dynamically defines accessor methods for each search criteria field.
                # For example, if SEARCH_CRITERIA_FIELDS includes :topic, this creates:
                #   def topic
                #     @topic ||= @search_criteria.fetch(:topic)
                #   end
                SEARCH_CRITERIA_FIELDS.each do |q|
                  # Example for q = :topic:
                  # def topic
                  #   @topic ||= @search_criteria.fetch(:topic)
                  # end
                  class_eval <<~RUBY, __FILE__, __LINE__ + 1
                    # def topic
                    #   @topic ||= @search_criteria.fetch(:topic)
                    # end

                    def #{q}
                      @#{q} ||= @search_criteria.fetch(:#{q})
                    end
                  RUBY
                end

                # @return [#call] Finds and builds the lookup matcher
                # @note We create one instance for all matchings in a search. That way in case
                #   someone would want a stateful matcher, this can be done.
                def current_matcher
                  return @current_matcher if @current_matcher

                  found_matcher_class = Web.config.ui.search.matchers.find do |matcher_class|
                    # Search only in active matchers for the current topic
                    matcher_class.active?(@topic) && matcher_class.name == matcher
                  end

                  # This should never happen. Report if you encounter this
                  found_matcher_class || raise(Karafka::Errors::UnsupportedCaseError, matcher)

                  @current_matcher = found_matcher_class.new
                end

                # @return [Karafka::Pro::Iterator]
                def iterator
                  return @iterator if @iterator

                  # Establish starting point
                  start = case offset_type
                  when "latest"
                    messages_per_partition * -1
                  when "offset"
                    offset
                  when "timestamp"
                    # Kafka timestamp of message is in ms, we need a second precision for `Time#at`
                    Time.at(timestamp / 1_000.to_f)
                  else
                    # This should never happen. Contact us if you see this.
                    raise ::Karafka::Errors::UnsupportedCaseError, offset_type
                  end

                  iterator_query = {
                    @topic => partitions_to_search.to_h { |par| [par, start] }
                  }

                  @iterator = Karafka::Pro::Iterator.new(iterator_query)
                end

                # Runs the search, measures its time and collects needed metrics
                # It uses the selected search matcher.
                def search_with_stats
                  started_at = monotonic_now
                  started_at_time = Time.now
                  @high_offsets = read_high_offsets

                  # None of the requested partitions exist in this topic or have the requested
                  # offset, so there is nothing to search. Returning empty is what keeps the
                  # reported scope honest and it also guards the
                  # `limit / partitions_to_search.size` division in `messages_per_partition` below.
                  if partitions_to_search.empty?
                    @stop_reason = :eof
                    @totals_stats[:time_taken] = monotonic_now - started_at

                    return
                  end

                  per_partition = messages_per_partition

                  iterator.each do |message|
                    @current_partition = message.partition

                    # If we reached the total limit of messages we should check per request
                    # If we are running search for too long, we should also stop. This prevents
                    # a case where slow matcher would cause Web UI to hang and never finish
                    if @totals_stats[:checked] >= limit
                      @stop_reason = :limit
                      iterator.stop
                      next
                    end

                    if (monotonic_now - started_at) > @timeout
                      @stop_reason = :timeout
                      iterator.stop
                      next
                    end

                    # If we checked enough per this partition or we reached the moment when the
                    # lookup started we should stop. We do not go beyond it to prevent endless
                    # lookups on partitions that have a lot of messages being written to them in
                    # real time
                    if current_stats[:checked] >= per_partition ||
                        written_after_start?(message, started_at_time)
                      iterator.stop_current_partition
                      next
                    end

                    @totals_stats[:checked] += 1
                    current_stats[:checked] += 1
                    current_stats[:first_message] ||= message
                    current_stats[:last_message] = message

                    if current_matcher.call(message, phrase)
                      @matched << message

                      current_stats[:matched] += 1
                      @totals_stats[:matched] += 1
                    end

                    message.clean!(metadata: false)
                  end

                  @stop_reason ||= :eof

                  iterator.stop

                  @totals_stats[:time_taken] = monotonic_now - started_at
                end

                # @return [Hash] statistics of the partition for which message we're currently
                #   checking.
                def current_stats
                  @partitions_stats[@current_partition]
                end

                # Integer division floors to zero once there are more partitions than the total
                # limit, so this is clamped to at least one message per partition. Both callers
                # degenerate on a zero: the per-partition cap would check nothing, and the
                # "latest" look-back would become `0`, which the iterator reads as an absolute
                # offset and so searches from the oldest message rather than from the end.
                #
                # @return [Integer] messages to check per partition, never less than one
                def messages_per_partition
                  [limit / partitions_to_search.size, 1].max
                end

                # @param message [Karafka::Messages::Message]
                # @param started_at_time [Time] when the lookup started
                # @return [Boolean] was this message written after the lookup started
                def written_after_start?(message, started_at_time)
                  return message.timestamp > started_at_time if offset_type == "latest"

                  message.offset >= @high_offsets.fetch(message.partition)
                end

                # @return [Hash{Integer => Integer}] high watermark offsets of the requested
                #   partitions. Empty for the search from latest, that does not need them
                def read_high_offsets
                  return {} if offset_type == "latest"

                  specs = requested_partitions.map { |id| { partition: id, offset: :latest } }

                  # Closing an admin client takes much longer than the read itself, so we use a
                  # consumer
                  Web::Ui::Lib::Admin.with_consumer do |consumer|
                    consumer
                      .read_partition_offsets({ @topic => specs })
                      .to_h { |result| [result[:partition], result[:offset]] }
                  end
                end

                # @return [Array<Integer>] partitions in which we're supposed to search
                def partitions_to_search
                  return @partitions_to_search if @partitions_to_search

                  @partitions_to_search = requested_partitions

                  # A partition that ends before the requested offset has nothing to search in and
                  # the iterator would read it from the beginning
                  if offset_type == "offset"
                    @partitions_to_search = @partitions_to_search.select do |id|
                      @high_offsets.fetch(id) > offset
                    end
                  end

                  @partitions_to_search
                end

                # @return [Array<Integer>] existing partitions from the requested search scope
                def requested_partitions
                  # Lets start with assumption that we search in all the partitions
                  existing = (0...@partitions_count).to_a

                  return existing if partitions.include?("all")

                  # If in the search query there is no "all", we pick only partitions that do exist
                  # in the topic that were part of the requested search scope
                  existing & partitions.map(&:to_i)
                end
              end
            end
          end
        end
      end
    end
  end
end
