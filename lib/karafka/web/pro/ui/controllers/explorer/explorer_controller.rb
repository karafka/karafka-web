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
        module Controllers
          module Explorer
            # Data explorer controller
            class ExplorerController < BaseController
              self.filterable_attributes = %w[
                topic_name
              ].freeze

              # Lists all the topics we can explore
              def index
                @topics = Models::Cluster::Topic
                  .all
                  .sort_by { |topic| topic[:topic_name] }

                unless Web::Ui::Lib::EffectiveConfig.internal_topics?
                  @topics.reject! { |topic| topic[:topic_name].start_with?("__") }
                end

                @topics = filter(@topics)

                render
              end

              # Displays aggregated messages from (potentially) all partitions of a topic
              #
              # @param topic_id [String]
              #
              # @note This view may not be 100% accurate because we merge multiple partitions data
              #   into a single view and this is never accurate. It can be used however to quickly
              #   look at most recent data flowing, etc, hence it is still useful for aggregated
              #   metrics information
              #
              # @note We cannot use offset references here because each of the partitions may have
              #   completely different values
              def topic(topic_id)
                @visibility_filter = ::Karafka::Web.config.ui.policies.messages

                @topic_id = topic_id
                @partitions_count = Models::Cluster::Topic.partitions_count(topic_id)

                @active_partitions, materialized_page, @limited = Paginators::Partitions.call(
                  @partitions_count, @params.current_page
                )

                @messages, next_page = Models::Message.topic_page(
                  topic_id, @active_partitions, materialized_page
                )

                paginate(@params.current_page, next_page)

                render
              end

              # Shows messages available in a given partition
              #
              # @param topic_id [String]
              # @param partition_id [Integer]
              def partition(topic_id, partition_id)
                @visibility_filter = ::Karafka::Web.config.ui.policies.messages
                @topic_id = topic_id
                @partition_id = partition_id
                @watermark_offsets = Web::Ui::Models::Cluster::WatermarkOffsets.find(topic_id, partition_id)
                @partitions_count = Models::Cluster::Topic.partitions_count(topic_id)

                previous_offset, @messages, next_offset = current_partition_data

                paginate(
                  previous_offset,
                  @params.current_offset,
                  next_offset,
                  # If message is an array, it means it's a compacted dummy offset representation
                  @messages.map { |message| message.is_a?(Array) ? message.last : message.offset }
                )

                render
              end

              # Displays given message
              #
              # @param topic_id [String]
              # @param partition_id [Integer]
              # @param offset [Integer] offset of the message we want to display
              # @param paginate [Boolean] do we want to have pagination
              def show(topic_id, partition_id, offset, paginate: true)
                Lib::PatternsDetector.new.call

                @visibility_filter = ::Karafka::Web.config.ui.policies.messages
                @topic_id = topic_id
                @partition_id = partition_id
                @offset = offset

                watermark_offsets = Web::Ui::Models::Cluster::WatermarkOffsets.find(topic_id, partition_id)

                @message = Models::Message.find(
                  @topic_id,
                  @partition_id,
                  @offset,
                  watermark_offsets: watermark_offsets
                )

                # Only if it is not a compacted message we can deserialize stuff
                if @message
                  @safe_key = Web::Pro::Ui::Lib::SafeRunner.new { @message.key }.tap(&:call)
                  @safe_headers = Web::Pro::Ui::Lib::SafeRunner.new { @message.headers }.tap(&:call)
                  @safe_payload = Web::Pro::Ui::Lib::SafeRunner.new { @message.payload }.tap(&:call)
                  @safe_pretty_payload = Web::Pro::Ui::Lib::SafeRunner.new do
                    Web::Json.pretty_generate(@safe_payload.result)
                  end.tap(&:call)
                end

                # This may be off for certain views like recent view where we are interested only
                # in the most recent all the time. It does not make any sense to display pagination
                # there
                #
                # We need watermark offsets to decide if we can paginate left and right
                # We check that because it may have got here via the transactional flow
                paginate(offset, watermark_offsets.low, watermark_offsets.high) if paginate

                render
              end

              # Displays the most recent message on a topic/partition
              #
              # @param topic_id [String]
              # @param partition_id [Integer, nil] partition we're interested in or nil if we are
              #   interested in the most recent message from all the partitions
              def recent(topic_id, partition_id)
                if partition_id
                  active_partitions = [partition_id]
                else
                  partitions_count = Models::Cluster::Topic.partitions_count(topic_id)
                  active_partitions, = Paginators::Partitions.call(partitions_count, 1)
                end

                recent = nil

                # This selects first pages with most recent messages and moves to next if first
                # contains only compacted data, etc.
                #
                # We do it until we find a message we could refer to (if doable) within first
                # ten pages
                10.times do |page|
                  messages, = Models::Message.topic_page(topic_id, active_partitions, page + 1)

                  # Selects newest out of all partitions
                  # Reject compacted messages and transaction-related once
                  recent = messages.reject { |message| message.is_a?(Array) }.max_by(&:timestamp)

                  break if recent
                end

                recent || not_found!

                show(topic_id, recent.partition, recent.offset, paginate: false)
              end

              # Computes a page on which the given offset is in the middle of the page if possible
              # Useful often when debugging to be able to quickly jump to the historical location
              # of message and its surrounding to understand failure
              #
              # @param topic_id [String]
              # @param partition_id [Integer]
              # @param offset [Integer] offset of the message we want to display
              def surrounding(topic_id, partition_id, offset)
                watermark_offsets = Web::Ui::Models::Cluster::WatermarkOffsets.find(topic_id, partition_id)

                not_found! if offset < watermark_offsets.low
                not_found! if offset >= watermark_offsets.high

                # Assume we start from this offset
                shift = 0
                elements = 0

                # One read, so the page window is built for one elements count
                per_page = Web::Ui::Lib::EffectiveConfig.per_page

                # Position the offset as close to the middle of offset based page as possible
                per_page.times do
                  break if elements >= per_page

                  elements += 1 if offset + shift < watermark_offsets.high

                  if offset - shift > watermark_offsets.low
                    shift += 1
                    elements += 1
                  end
                end

                target = offset - shift

                redirect("explorer/topics/#{topic_id}/#{partition_id}?offset=#{target}")
              end

              # Finds the closest offset matching the requested time and redirects to this location
              # Note, that it redirects to closest but always younger.
              #
              # @param topic_id [String]
              # @param partition_id [Integer]
              # @param time [Time] time of the message
              def closest(topic_id, partition_id, time)
                target = Web::Ui::Lib::Admin.read_topic(topic_id, partition_id, 1, time).first

                partition_path = "explorer/topics/#{topic_id}/#{partition_id}"
                # When the requested time is beyond the last message (no match), we leave the offset
                # off so the Explorer lands on its default view - the latest page of results - which
                # is the closest data to a future time. Karafka 2.6's `read_topic` returns nothing
                # for such a time (it used to return the newest message).
                partition_path += "?offset=#{target.offset}" if target

                redirect(partition_path)
              end

              private

              # Fetches current page data
              # @return [Array] fetched data with pagination information for the requested
              #   partition
              def current_partition_data
                Models::Message.offset_page(
                  @topic_id,
                  @partition_id,
                  @params.current_offset,
                  @watermark_offsets
                )
              end
            end
          end
        end
      end
    end
  end
end
