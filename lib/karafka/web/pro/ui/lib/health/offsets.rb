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
          module Health
            # Committed offsets of a consumer group for one topic, read straight from Kafka.
            # Shared by the Web UI Delete Offsets action and the matching MCP tool
            class Offsets
              # @param consumer_group_id [String] consumer group id as the Web UI shows it
              # @param topic_name [String]
              def initialize(consumer_group_id, topic_name)
                @consumer_group_id = consumer_group_id
                @topic_name = topic_name
                @kafka_group_id = nil
                @partitions = nil
              end

              # @return [String] group id as Kafka lists it. It can differ in encoding
              # @raise [Web::Errors::Ui::NotFoundError] when Kafka does not list the group
              def kafka_group_id
                @kafka_group_id ||= Models::Cluster::ConsumerGroup.kafka_id(@consumer_group_id) ||
                  raise(Web::Errors::Ui::NotFoundError, @consumer_group_id)
              end

              # We read the offsets straight from Kafka rather than through the cluster lags,
              # which hide inactive topics and topics outside the Web UI routing. Those abandoned
              # topics are the ones whose offsets usually need deleting.
              #
              # @return [Hash{Integer => Hash}] committed offset and lag per partition
              # @raise [Web::Errors::Ui::NotFoundError] when the topic does not exist
              def partitions
                @partitions ||= begin
                  partitions = ::Karafka::Admin
                    .read_lags_with_offsets({ kafka_group_id => [@topic_name] })
                    .dig(kafka_group_id, @topic_name)

                  if partitions.nil? || partitions.empty?
                    raise(Web::Errors::Ui::NotFoundError, @topic_name)
                  end

                  partitions
                end
              end

              # Deletes the committed offsets of the group on all the topic partitions
              #
              # @raise [::Karafka::Errors::ConsumerGroupSubscribedToTopicError] when the group
              #   consumes the topic
              def delete
                ::Karafka::Admin.delete_consumer_group_offsets(kafka_group_id, [@topic_name])
              end
            end
          end
        end
      end
    end
  end
end
