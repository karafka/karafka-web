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
          module Contracts
            # Validates the arguments of the tools that change one topic
            class Topic < Base
              arguments :topic_name, :expected_partition_count, :dry_run

              required(:topic_name) { |val| val.is_a?(String) && !val.empty? }
              optional(:expected_partition_count) { |val| val.is_a?(Integer) && val >= 1 }
              optional(:dry_run) { |val| [true, false].include?(val) }

              # Shows that the agent looked at the topic it is about to delete
              virtual do |data, errors|
                next unless errors.empty?
                next if data[:dry_run] || data.key?(:expected_partition_count)

                [[%i[expected_partition_count], :missing]]
              end
            end
          end
        end
      end
    end
  end
end
