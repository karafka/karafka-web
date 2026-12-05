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
        module Helpers
          # Paths and labels of the consumer groups views
          module ConsumerGroupsHelper
            # @param group_id [String] consumer group id
            # @param page [String] page of the consumer group (`overview`, `members`, `topics` or
            #   `offsets`)
            # @return [String] path to the consumer group page. Kafka group ids may hold
            #   any character, so the id is encoded as a single path segment.
            def consumer_group_path(group_id, page = "overview")
              root_path("consumer_groups", URI.encode_uri_component(group_id), page)
            end

            # @param group_id [String] consumer group id
            # @param topic_name [String] name of the topic
            # @return [String] path to the deletion of the consumer group offsets for the topic
            def consumer_group_offsets_deletion_path(group_id, topic_name)
              root_path(
                "consumer_groups",
                URI.encode_uri_component(group_id),
                "topics",
                topic_name,
                "delete"
              )
            end

            # @param group_id [String] consumer group id
            # @param topic_name [String] name of the topic
            # @return [String] path to the consumer group committed offsets filtered to the topic
            def consumer_group_topic_offsets_path(group_id, topic_name)
              value = Rack::Utils.escape(topic_name)

              "#{consumer_group_path(group_id, "offsets")}" \
                "?filter[field]=topic_name&filter[value]=#{value}"
            end

            # @param group_id [String] consumer group id
            # @param member_id [String] member id of the consumer group
            # @return [String] path to the consumer group members filtered to the given member
            def consumer_group_member_path(group_id, member_id)
              value = Rack::Utils.escape(member_id)

              "#{consumer_group_path(group_id, "members")}" \
                "?filter[field]=member_id&filter[value]=#{value}"
            end

            # @param type [Symbol, nil] consumer group type (rebalance protocol) reported by Kafka
            # @return [String] human readable rebalance protocol of the consumer group
            def consumer_group_protocol_label(type)
              case type
              when :consumer then "consumer"
              when :classic then "classic"
              else
                "unknown"
              end
            end
          end
        end
      end
    end
  end
end
