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
      module Mcp
        module Tools
          # Routing of the application, as on the Web UI Routing page
          class Routing < Base
            include Listing

            tool(
              "karafka_routing",
              <<~TEXT.tr("\n", " ").strip,
                What this application is set up to consume: one row per routed topic with its
                consumer group or share group, subscription group, type (pattern type, or share),
                multiplexing, whether it is active in the routing and whether a running process
                has it assigned. Use it to get consumer group ids and the topic_id for
                karafka_routing_topic.
              TEXT
              contract: Contracts::GroupTopics.new,
              properties: GROUP_TOPICS_PROPERTIES
            )

            # @return [Array(String, String)] Web UI request of the matching page
            def ui_request
              ["GET", "/routing"]
            end

            private

            # @return [Hash] routing data
            def fetch
              Ui::Lib::PatternsDetector.new.call

              assigned = Ui::Lib::Routing.assigned_topics

              topics = Ui::Lib::Routing.groups.flat_map do |group|
                group.topics.to_a.select { |topic| listed?(group.id, topic.name) }.map do |topic|
                  serialize(group, topic, assigned[group.id.to_s].include?(topic.name))
                end
              end

              list(:topics, topics)
            end

            # @param group [Karafka::Routing::ConsumerGroup, Karafka::Routing::ShareGroup]
            # @param topic [Karafka::Routing::Topic]
            # @param assigned [Boolean] is the topic assigned to any active process
            # @return [Hash] routed topic details
            def serialize(group, topic, assigned)
              subscription_group = topic.subscription_group
              multiplexing = subscription_group.multiplexing
              multiplexed = subscription_group.multiplexing?

              {
                topic_id: topic.id,
                topic_name: topic.name,
                consumer_group_id: group.id,
                group_type: group.group_type,
                subscription_group_id: subscription_group.id,
                type: Ui::Lib::Routing.type(topic),
                multiplexing: multiplexed ? { min: multiplexing.min, max: multiplexing.max } : nil,
                assigned: assigned,
                active: topic.active?
              }
            end
          end
        end
      end
    end
  end
end
