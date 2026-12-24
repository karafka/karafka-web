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
          # Dead letter queue topics, as on the Web UI DLQ page
          class DeadLetterQueues < Base
            include Listing

            tool(
              "karafka_dead_letter_queues",
              <<~TEXT.tr("\n", " ").strip,
                Names and partition counts of the dead letter queue topics: those the routing uses
                and those that match the configured name patterns. When the messages tools are
                enabled, read their messages with karafka_topic_messages.
              TEXT
              contract: Contracts::Listing.new,
              properties: LIMIT_PROPERTIES
            )

            # @return [Array(String, String)] Web UI request of the matching page
            def ui_request
              ["GET", "/dead_letter_queues"]
            end

            private

            # @return [Hash] dead letter queue topics
            def fetch
              topics = Ui::Lib::DeadLetterQueues.topics.map do |topic|
                { topic_name: topic[:topic_name], partition_count: topic[:partition_count] }
              end

              list(:topics, topics)
            end
          end
        end
      end
    end
  end
end
