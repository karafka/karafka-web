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
          module Settings
            # Builds the new settings from the stored ones and the normalized form data. A save
            # changes only what the form offered: a tool the form did not show keeps its state, so
            # a tool the boot config gained after the page was rendered is not turned off by the
            # save
            module Transform
              class << self
                # @param settings [Hash] stored settings to update
                # @param form [Hash] normalized form data (see {Normalizer})
                # @param config [Karafka::Core::Configurable::Node] web config
                # @return [Hash] settings with the offered changes applied
                def call(settings, form, config)
                  mcp = settings.fetch(:mcp, {})
                  boot_tools = Mcp::Presets.tools(config.mcp.changing_tools)
                  # A tool the boot config does not enable is not offered, so a save cannot
                  # remove it from the disabled list
                  offered = form[:changing_tools].slice(*boot_tools)
                  disabled = mcp.fetch(:disabled_changing_tools, []) - offered.keys
                  offered.each { |name, on| disabled << name unless on }

                  changed = mcp.merge(disabled_changing_tools: disabled)

                  # A setting the boot config has off is not offered, so it stays without an
                  # override
                  if !form[:messages_active].nil? && config.mcp.messages.active
                    changed = changed.merge(messages: { active: form[:messages_active] })
                  end

                  settings.merge(mcp: changed)
                end
              end
            end
          end
        end
      end
    end
  end
end
