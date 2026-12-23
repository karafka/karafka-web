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
          module Policies
            # Settings policies setup class. Allows for limiting which runtime settings changes can
            # be saved from the Web UI Settings page.
            class Settings
              # Should it be allowed to save the requested settings
              #
              # @param _env [Hash] Rack env of the request
              # @param current [Hash] settings in effect before the save
              # @param requested [Hash] settings in effect after the save
              # @return [Boolean] true if we should allow saving them
              # @note Allows only narrowing by default: no tool may be enabled that is not enabled
              #   in the current settings and the messages tools may not be turned on when they are
              #   off. Override it to allow enabling again what was disabled at runtime.
              def change?(_env, current, requested)
                current_tools = current.dig(:mcp, :changing_tools)
                requested_tools = requested.dig(:mcp, :changing_tools)

                return false unless (requested_tools - current_tools).empty?

                current.dig(:mcp, :messages, :active) || !requested.dig(:mcp, :messages, :active)
              end
            end
          end
        end
      end
    end
  end
end
