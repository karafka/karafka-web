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
          # Bounds and filters the lists of the tools, as clusters can have thousands of topics and
          # agents have a limited context
          module Listing
            # Items returned when the agent gives no limit
            DEFAULT_LIMIT = 50

            # Most items a tool returns
            MAX_LIMIT = 200

            # Limit argument of the tools
            LIMIT_PROPERTIES = {
              limit: {
                type: "integer",
                minimum: 1,
                maximum: MAX_LIMIT,
                default: DEFAULT_LIMIT,
                description: "Most items to return"
              }
            }.freeze

            # Filters of the tools that list topics of consumer groups
            GROUP_TOPICS_PROPERTIES = {
              consumer_group_id: { type: "string", description: "Only this consumer group (exact id)" },
              topic_name: { type: "string", description: "Only this topic (exact name)" }
            }.merge(LIMIT_PROPERTIES).freeze

            private

            # @param key [Symbol] name of the list in the result
            # @param items [Array] all the matching items, the most important first
            # @return [Hash] first items up to the limit, with the count of all of them
            def list(key, items)
              listed = items.first(limit)

              { :total_count => items.size, :truncated => listed.size < items.size, key => listed }
            end

            # @return [Integer] most items to return
            def limit
              @arguments.fetch(:limit, DEFAULT_LIMIT)
            end

            # @param consumer_group_id [String]
            # @param topic_name [String]
            # @return [Boolean] do the filters from the arguments accept this consumer group topic
            def listed?(consumer_group_id, topic_name)
              [
                [:consumer_group_id, consumer_group_id],
                [:topic_name, topic_name]
              ].all? { |name, value| !@arguments.key?(name) || @arguments[name] == value }
            end
          end
        end
      end
    end
  end
end
