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
          module Health
            # Resets the committed offsets of any consumer group, also of groups the Web UI does not
            # manage, to the earliest or latest offsets, to a time or to a given offset. The new
            # offsets are previewed before they are applied.
            class ResetsController < BaseController
              # Format of the `datetime-local` input value
              TIME_FORMAT = /\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}\z/

              # Kafka offsets are signed 64-bit integers
              MAX_OFFSET = (2**63) - 1

              private_constant :TIME_FORMAT, :MAX_OFFSET

              # Renders the reset form and, once a position is selected, the preview of the reset
              #
              # @param group_id [String] consumer group id
              # @param form_error [Rdkafka::RdkafkaError, Rdkafka::Config::ConfigError, nil] error
              #   of a failed reset
              def edit(group_id, form_error: nil)
                bootstrap!(group_id)

                @form_error = form_error

                render
              end

              # Moves the committed offsets to the selected position
              #
              # @param group_id [String] consumer group id
              def update(group_id)
                bootstrap!(group_id)

                return edit(group_id) unless @plan && @consumer_group.members.empty?

                begin
                  @plan.apply
                rescue ::Karafka::Errors::ConsumerGroupNotEmptyError
                  return edit(group_id)
                rescue Rdkafka::RdkafkaError, Rdkafka::Config::ConfigError => e
                  return edit(group_id, form_error: e)
                end

                redirect(
                  "health/consumer_groups/#{URI.encode_uri_component(group_id)}/offsets",
                  success: format_flash("Offsets of consumer group ? have been reset", group_id)
                )
              end

              private

              # @param group_id [String] consumer group id
              def bootstrap!(group_id)
                deny! unless ::Karafka::Web.config.ui.policies.consumer_groups.reset_offsets?(group_id)

                @consumer_group = Models::Cluster::ConsumerGroup.find(group_id)
                @offsets = @consumer_group.offsets
                @topics_names = @offsets.map { |partition| partition[:topic_name] }.uniq

                @topic = @params.fetch(:topic, "")
                @position = @params.fetch(:position, "")
                @value = @params.fetch(:value, "")
                @errors = []

                return if @position.empty?

                @errors << "Unknown position" unless Models::Cluster::OffsetsReset::POSITIONS.include?(@position)
                @errors << "Unknown topic" unless @topic.empty? || @topics_names.include?(@topic)

                value = parse_value

                return unless @errors.empty?

                partitions = @offsets.select do |partition|
                  @topic.empty? || partition[:topic_name] == @topic
                end

                @plan = Models::Cluster::OffsetsReset.new(@consumer_group.id, partitions, @position, value)
              end

              # @return [Time, Integer, nil] time or offset the position needs
              def parse_value
                case @position
                when "offset"
                  offset = @value.match?(/\A\d+\z/) ? @value.to_i : -1

                  return offset if offset.between?(0, MAX_OFFSET)

                  @errors << "Offset needs to be an integer that is 0 or greater"
                when "time"
                  if @value.match?(TIME_FORMAT)
                    # Time.utc rolls invalid dates over (Feb 30 becomes Mar 2), so we reject times
                    # that do not format back to the input
                    time = Time.utc(*@value.scan(/\d+/).map(&:to_i))

                    return time if time.strftime("%Y-%m-%dT%H:%M") == @value
                  end

                  @errors << "Time needs to be a valid UTC date and time"
                end

                nil
              rescue ArgumentError
                @errors << "Time needs to be a valid UTC date and time"

                nil
              end
            end
          end
        end
      end
    end
  end
end
