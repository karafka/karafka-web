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
            # Committed offsets of a consumer group for a topic. Kafka keeps them after the
            # consumer group stops consuming the topic, so the topic keeps showing up in the
            # consumer group topics and lags with an ever-growing lag. Deleting them removes the
            # topic from there.
            class OffsetsController < BaseController
              # Renders a confirmation page for the offsets removal since it is a sensitive
              # operation
              #
              # @param consumer_group_id [String]
              # @param topic_name [String] name of the topic
              # @param subscribed [Boolean] true when Kafka rejected the deletion because the
              #   consumer group is subscribed to the topic
              # @param form_error [Rdkafka::RdkafkaError, Rdkafka::Config::ConfigError, nil] error
              #   of a failed deletion
              def edit(consumer_group_id, topic_name, subscribed: false, form_error: nil)
                bootstrap!(consumer_group_id, topic_name)

                @subscribed = subscribed
                @form_error = form_error

                render
              end

              # Deletes the committed offsets of the consumer group on all the topic partitions
              #
              # @param consumer_group_id [String]
              # @param topic_name [String] name of the topic
              def delete(consumer_group_id, topic_name)
                bootstrap!(consumer_group_id, topic_name)

                begin
                  ::Karafka::Admin.delete_consumer_group_offsets(@kafka_group_id, [topic_name])
                rescue ::Karafka::Errors::ConsumerGroupSubscribedToTopicError
                  return edit(consumer_group_id, topic_name, subscribed: true)
                rescue Rdkafka::RdkafkaError, Rdkafka::Config::ConfigError => e
                  return edit(consumer_group_id, topic_name, form_error: e)
                end

                redirect(
                  "consumer_groups/#{URI.encode_uri_component(consumer_group_id)}/topics",
                  success: format_flash(
                    "Offsets of consumer group ? for topic ? have been deleted",
                    consumer_group_id,
                    topic_name
                  )
                )
              end

              private

              # @param consumer_group_id [String]
              # @param topic_name [String] name of the topic
              def bootstrap!(consumer_group_id, topic_name)
                policy = ::Karafka::Web.config.ui.policies.consumer_groups

                deny! unless policy.delete_offsets?(consumer_group_id, topic_name)

                @consumer_group_id = consumer_group_id
                @topic_name = topic_name

                # Kafka has to be queried with the group id it lists, which differs in encoding
                @kafka_group_id = Models::Cluster::ConsumerGroup.kafka_id(consumer_group_id)

                not_found!(consumer_group_id) unless @kafka_group_id

                # We read the offsets of this topic straight from Kafka rather than through the
                # cluster lags, which hide inactive topics and topics outside the Web UI routing.
                # Those abandoned topics are the ones whose offsets usually need deleting.
                partitions = ::Karafka::Admin
                  .read_lags_with_offsets({ @kafka_group_id => [topic_name] })
                  .dig(@kafka_group_id, topic_name)

                not_found!(topic_name) if partitions.nil? || partitions.empty?

                @cluster_partitions = partitions.map do |partition_id, details|
                  { id: partition_id, lag: details.fetch(:lag), stored_offset: details.fetch(:offset) }
                end
              end
            end
          end
        end
      end
    end
  end
end
