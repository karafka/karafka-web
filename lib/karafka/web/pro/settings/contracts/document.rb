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
      module Settings
        module Contracts
          # Checks that a record read from the settings topic is a settings document this
          # version understands. A record that breaks one of these rules makes the settings
          # unavailable, so nothing that reads it can act on a half-known state
          class Document < Web::Contracts::Base
            configure

            required(:schema_version) { |val| val == Store::SCHEMA_VERSION }
            required(:version) { |val| val.is_a?(Integer) }
            required(:settings) { |val| val.is_a?(Hash) }

            # An optional key is skipped when its parent is not a Hash, so every level needs
            # its own Hash rule. Without it a `ui: "x"` record would pass and every page that
            # digs the stored values would break on it
            nested(:settings) do
              optional(:mcp) { |val| val.is_a?(Hash) }

              nested(:mcp) do
                optional(:disabled_changing_tools) do |val|
                  val.is_a?(Array) && val.all?(String)
                end

                optional(:messages) { |val| val.is_a?(Hash) }

                nested(:messages) do
                  optional(:active) { |val| [nil, true, false].include?(val) }
                end
              end

              optional(:commanding) { |val| val.is_a?(Hash) }

              nested(:commanding) do
                optional(:active) { |val| [true, false].include?(val) }
              end

              optional(:ui) { |val| val.is_a?(Hash) }

              nested(:ui) do
                optional(:topics) { |val| val.is_a?(Hash) }

                nested(:topics) do
                  optional(:management) { |val| val.is_a?(Hash) }

                  nested(:management) do
                    optional(:active) { |val| [true, false].include?(val) }
                  end
                end

                optional(:visibility) { |val| val.is_a?(Hash) }

                nested(:visibility) do
                  optional(:internal_topics) { |val| [true, false].include?(val) }
                  optional(:active_topics_cluster_lags_only) { |val| [true, false].include?(val) }
                end

                optional(:per_page) { |val| val.is_a?(Integer) && (1..100).cover?(val) }
                optional(:lso_threshold) { |val| val.is_a?(Integer) && val >= 0 }
                optional(:max_visible_payload_size) { |val| val.is_a?(Integer) && val >= 1 }
              end
            end
          end
        end
      end
    end
  end
end
