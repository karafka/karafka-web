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
          module ConsumerGroups
            # Resets the committed offsets of any consumer group, also of groups the Web UI does not
            # manage, to the earliest or latest offsets, to a time or to a given offset. The new
            # offsets are previewed before they are applied.
            class ResetsController < BaseController
              # Renders the reset form and, once an offset type is selected, the preview of the
              # reset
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

                return edit(group_id) unless @plan

                begin
                  @plan.apply
                rescue ::Karafka::Errors::ConsumerGroupNotEmptyError
                  return edit(group_id)
                rescue Rdkafka::RdkafkaError, Rdkafka::Config::ConfigError => e
                  return edit(group_id, form_error: e)
                end

                redirect(
                  "consumer_groups/#{URI.encode_uri_component(group_id)}/offsets",
                  success: format_flash("Offsets of consumer group ? have been reset", group_id)
                )
              end

              private

              # @param group_id [String] consumer group id
              def bootstrap!(group_id)
                deny! unless ::Karafka::Web.config.ui.policies.consumer_groups.reset_offsets?(group_id)

                @consumer_group = Models::Cluster::ConsumerGroup.find(group_id)
                @offsets = @consumer_group.offsets
                @topic_names = @offsets.map { |partition| partition[:topic_name] }.uniq
                @reset_form = Lib::ConsumerGroups::Resetting::Normalizer.call(params)
                @errors = {}
                @plan = nil

                return if @reset_form[:offset_type].empty?

                @errors = Lib::ConsumerGroups::Resetting::Contracts::Form.new.call(
                  @reset_form.merge(topic_names: @topic_names)
                ).errors

                return unless @errors.empty?

                topic = @reset_form[:topic]
                offset_type = @reset_form[:offset_type]

                partitions = @offsets.select do |partition|
                  topic.empty? || partition[:topic_name] == topic
                end

                value = %w[offset timestamp].include?(offset_type) ? @reset_form[offset_type.to_sym].to_i : nil

                @plan = Models::Cluster::OffsetsReset.new(@consumer_group.id, partitions, offset_type, value)
              end
            end
          end
        end
      end
    end
  end
end
