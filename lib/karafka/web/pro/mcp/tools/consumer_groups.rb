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
          # State of the routing consumer groups as Kafka describes them
          class ConsumerGroups < Base
            include Listing

            tool(
              "karafka_consumer_groups",
              <<~TEXT.tr("\n", " ").strip,
                State of the consumer groups from the routing according to Kafka: state (stable,
                empty, preparing_rebalance and others), partition assignor, coordinator broker and
                members with their client id, host, group instance id and assigned partitions per
                topic. Use it to check for rebalances and groups without members. For lags use
                karafka_health, and to find which Karafka process has a partition use
                karafka_partitions.
              TEXT
              contract: Contracts::ConsumerGroups.new,
              properties: {
                consumer_group_id: { type: "string", description: "Only this consumer group (exact id)" }
              }.merge(LIMIT_PROPERTIES)
            )

            # @return [Array(String, String)] Web UI request of the matching page
            def ui_request
              ["GET", "/health/consumer_groups"]
            end

            private

            # @return [Hash] consumer groups data
            def fetch
              refuse_share_group!(@arguments[:consumer_group_id]) if @arguments.key?(:consumer_group_id)

              group_ids = ::Karafka::App.routes.consumer_groups.map(&:id)
              group_ids &= [@arguments[:consumer_group_id]] if @arguments.key?(:consumer_group_id)

              if group_ids.empty?
                raise Errors::Mcp::NoDataError, "The routing has no such consumer group. " \
                  "Call karafka_routing to list them"
              end

              listed = list(:consumer_groups, group_ids)

              listed.merge(
                consumer_groups: ::Karafka::Admin.describe_consumer_groups(listed[:consumer_groups])
              )
            end
          end
        end
      end
    end
  end
end
