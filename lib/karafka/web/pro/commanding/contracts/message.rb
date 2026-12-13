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
      module Commanding
        module Contracts
          # Validates commands topic messages before the Pro commands views render them.
          # The commands topic can also receive foreign or malformed messages and the command
          # views read these keys directly, so a message that fails this contract cannot be
          # rendered and the views show their incompatible-command placeholder instead.
          class Message < Web::Contracts::Base
            configure

            required(:schema_version) { |val| val == Dispatcher::SCHEMA_VERSION }
            required(:type) { |val| Dispatcher::TYPES.include?(val) }
            required(:command) { |val| val.is_a?(Hash) }
            # The views render the dispatch time with Time.at, which raises on non-finite values
            required(:dispatched_at) { |val| val.is_a?(Numeric) && val.finite? }
            # The request views iterate the matchers after defaulting nil to an empty hash
            optional(:matchers) { |val| val.nil? || val.is_a?(Hash) || val.is_a?(Array) }

            # Response rows and details read the process id of the responding process
            virtual do |data, errors|
              next unless errors.empty?
              next if data[:type] == "request"

              process = data[:process]
              next if process.is_a?(Hash) && process[:id].is_a?(String)

              [[%i[process id], :format]]
            end

            # The trace result details render the backtrace of each thread in the result
            virtual do |data, errors|
              next unless errors.empty?
              next unless data[:type] == "result" && data[:command][:name] == "consumers.trace"

              result = data[:result]
              next if result.is_a?(Hash) && result.values.all?(Hash)

              [[%i[result], :format]]
            end
          end
        end
      end
    end
  end
end
