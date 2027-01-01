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
            # Copies the committed offsets of a consumer group to another consumer group. A rename
            # is a copy that deletes the source consumer group afterwards.
            class CopiesController < BaseController
              # Renders the copy or rename form
              #
              # @param group_id [String] consumer group id
              # @param rename [Boolean] true when the source consumer group should be deleted
              # @param errors [Hash] form validation errors
              # @param not_empty_group_id [String, nil] consumer group Kafka refused to change
              #   because it has members
              # @param nothing_copied [Boolean] true when the consumer group has no committed
              #   offsets
              # @param form_error [Rdkafka::RdkafkaError, Rdkafka::Config::ConfigError, nil] error
              #   of a failed copy
              def new(
                group_id,
                rename,
                errors: {},
                not_empty_group_id: nil,
                nothing_copied: false,
                form_error: nil
              )
                bootstrap!(group_id, rename)

                @errors = errors
                @not_empty_group_id = not_empty_group_id
                @nothing_copied = nothing_copied
                @form_error = form_error

                render
              end

              # Copies or renames the consumer group
              #
              # @param group_id [String] consumer group id
              # @param rename [Boolean] true when the source consumer group should be deleted
              def create(group_id, rename)
                bootstrap!(group_id, rename)

                errors = Lib::ConsumerGroups::Copying::Contracts::Form.new.call(
                  @copy_form.merge(group_id: @consumer_group.id)
                ).errors

                return new(group_id, rename, errors: errors) unless errors.empty?

                target = @copy_form[:target]
                topic_names = @consumer_group.offsets.map { |partition| partition[:topic_name] }.uniq

                begin
                  copied = if rename
                    ::Karafka::Admin.rename_consumer_group(@consumer_group.id, target, topic_names)
                  else
                    ::Karafka::Admin.copy_consumer_group(@consumer_group.id, target, topic_names)
                  end
                rescue ::Karafka::Errors::ConsumerGroupNotEmptyError => e
                  return new(group_id, rename, not_empty_group_id: e.message)
                rescue Rdkafka::RdkafkaError, Rdkafka::Config::ConfigError => e
                  return new(group_id, rename, form_error: e)
                end

                return new(group_id, rename, nothing_copied: true) unless copied

                redirect(
                  "consumer_groups/#{URI.encode_uri_component(target)}/offsets",
                  success: format_flash(
                    rename ? "Consumer group ? has been renamed to ?" : "Consumer group ? has been copied to ?",
                    group_id,
                    target
                  )
                )
              end

              private

              # @param group_id [String] consumer group id
              # @param rename [Boolean] true when the source consumer group should be deleted
              def bootstrap!(group_id, rename)
                policy = ::Karafka::Web.config.ui.policies.consumer_groups

                deny! unless rename ? policy.rename?(group_id) : policy.copy?(group_id)

                @consumer_group = Models::Cluster::ConsumerGroup.find(group_id)
                @rename = rename
                @copy_form = Lib::ConsumerGroups::Copying::Normalizer.call(params)
              end
            end
          end
        end
      end
    end
  end
end
