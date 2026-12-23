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
      # Settings changed at runtime from the Web UI and stored in the settings topic. They can
      # only narrow what the boot config allows
      module Settings
        class << self
          # Validates that the settings config is correct
          #
          # @param config [Karafka::Core::Configurable::Node] web config
          def post_setup(config)
            Settings::Contracts::Config.new.validate!(config.to_h)
          end

          # @param tool [Class] changing MCP tool the boot config enables
          # @param document [Hash, false, nil] settings document to apply (see {Store.applied})
          # @return [Boolean] do the runtime settings keep it enabled. When they were never read
          #   successfully, no changing tool is, as the settings could have turned it off
          def tool_enabled?(tool, document = Store.applied)
            return true if document.nil?
            return false unless document

            disabled = document.dig(:settings, :mcp, :disabled_changing_tools)

            disabled.nil? || !disabled.include?(tool.name)
          end

          # @param document [Hash, false, nil] settings document to apply (see {Store.applied})
          # @return [Boolean] do the runtime settings keep the messages tools on when the boot
          #   config turns them on. When they were never read successfully, they do not
          def messages_active?(document = Store.applied)
            return true if document.nil?
            return false unless document

            document.dig(:settings, :mcp, :messages, :active) != false
          end

          # @param document [Hash, false, nil] settings document to apply (see {Store.applied})
          # @return [Hash] settings in effect: the boot config narrowed by the runtime settings
          def effective(document = Store.applied)
            config = ::Karafka::Web.config.mcp
            boot_tools = Mcp::Presets.tools(config.changing_tools)

            tools = Mcp::Server.changing_tools.select do |tool|
              boot_tools.include?(tool.name) && tool_enabled?(tool, document)
            end

            {
              mcp: {
                changing_tools: tools.map(&:name),
                messages: { active: config.messages.active && messages_active?(document) }
              }
            }
          end
        end
      end
    end
  end
end
