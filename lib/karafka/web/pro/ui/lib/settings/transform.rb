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

                  # The boot config has the messages tools off: the page did not offer them,
                  # so their stored value stays
                  if !form[:messages_active].nil? && config.mcp.messages.active
                    changed = changed.merge(messages: { active: form[:messages_active] })
                  end

                  settings = settings.merge(mcp: changed)

                  settings = off_only(
                    settings,
                    form[:commanding_active],
                    config.commanding.active,
                    %i[commanding active]
                  )

                  settings = off_only(
                    settings,
                    form[:topics_management_active],
                    config.ui.topics.management.active,
                    %i[ui topics management active]
                  )

                  settings = stored(
                    settings, form[:internal_topics], %i[ui visibility internal_topics]
                  )

                  settings = stored(
                    settings,
                    form[:active_topics_cluster_lags_only],
                    %i[ui visibility active_topics_cluster_lags_only]
                  )

                  settings = stored(settings, number(form[:per_page]), %i[ui per_page])
                  settings = stored(settings, number(form[:lso_threshold]), %i[ui lso_threshold])

                  stored(
                    settings,
                    number(form[:max_visible_payload_size]),
                    %i[ui max_visible_payload_size]
                  )
                end

                private

                # @param settings [Hash] stored settings
                # @param value [Boolean, nil] what the form posted for the flag, nil when absent
                # @param boot_on [Boolean] is the flag on in the boot config
                # @param path [Array<Symbol>] path of the flag inside the settings
                # @return [Hash] settings with the off-only flag turned off, turned back on
                #   (the key removed) or kept as stored when the form did not offer it
                def off_only(settings, value, boot_on, path)
                  return settings if value.nil? || !boot_on

                  value ? remove(settings, path) : store(settings, path, false)
                end

                # @param settings [Hash] stored settings
                # @param value [Object, nil] what the form posted, nil when absent
                # @param path [Array<Symbol>] path of the setting inside the settings
                # @return [Hash] settings with the value stored, with the key removed when the
                #   form posted the empty value, or kept as stored when the form did not offer it
                def stored(settings, value, path)
                  return settings if value.nil?
                  return remove(settings, path) if value == ""

                  store(settings, path, value)
                end

                # @param value [String, nil] the posted number
                # @return [Integer, String, nil] the posted number, the empty value or nil
                def number(value)
                  return value if value.nil? || value == ""

                  value.to_i
                end

                # @param settings [Hash] stored settings
                # @param path [Array<Symbol>] path inside the settings
                # @param value [Object] value to set at the path
                # @return [Hash] settings with the value set at the path, rebuilding each level
                #   so the stored settings are never mutated
                def store(settings, path, value)
                  head, *rest = path

                  return settings.merge(head => value) if rest.empty?

                  child = settings[head]
                  child = {} unless child.is_a?(Hash)

                  settings.merge(head => store(child, rest, value))
                end

                # @param settings [Hash] stored settings
                # @param path [Array<Symbol>] path inside the settings
                # @return [Hash] settings without the key at the path. A level left empty is
                #   removed with it
                def remove(settings, path)
                  head, *rest = path

                  return settings.reject { |key, _| key == head } if rest.empty?

                  child = settings[head]
                  return settings unless child.is_a?(Hash)

                  pruned = remove(child, rest)

                  if pruned.empty?
                    settings.reject { |key, _| key == head }
                  else
                    settings.merge(head => pruned)
                  end
                end
              end
            end
          end
        end
      end
    end
  end
end
