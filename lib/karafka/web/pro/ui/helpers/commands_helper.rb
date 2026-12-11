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
          # Commands topic messages display support for the Pro commands views
          module CommandsHelper
            # The commands topic can also receive foreign or malformed messages: tombstones,
            # payloads that are not command hashes, or hashes missing the keys the command
            # views read. Returns the payload only when a command view can render it, otherwise
            # `false`, so the views fall back to their incompatible-command placeholder instead
            # of raising and 500-ing the whole page.
            #
            # @param message [::Karafka::Messages::Message] a commands topic message
            # @return [Hash, false] the command payload when renderable, otherwise `false`
            def displayable_command(message)
              payload = message.payload

              return false unless payload.is_a?(Hash)
              return false unless payload[:schema_version] == Commanding::Dispatcher::SCHEMA_VERSION
              return false unless Commanding::Dispatcher::TYPES.include?(payload[:type])
              return false unless payload[:command].is_a?(Hash)
              return false unless payload[:dispatched_at].is_a?(Numeric)

              # Rows of both types read the process id of the responding process
              return false unless payload[:type] == "request" || payload[:process].is_a?(Hash)

              # The trace result details render the backtrace of each thread in the result
              if payload[:type] == "result" && payload[:command][:name] == "consumers.trace"
                return false unless payload[:result].is_a?(Hash)
                return false unless payload[:result].values.all?(Hash)
              end

              payload
            end
          end
        end
      end
    end
  end
end
