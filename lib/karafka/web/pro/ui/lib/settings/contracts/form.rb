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
            # Namespace for the runtime settings form contracts
            module Contracts
              # Validates the runtime settings form
              class Form < Web::Contracts::Base
                # Elements per page, from 1 to 100. Counts arrive as raw strings so a malformed
                # value is reported as such instead of being silently coerced
                PER_PAGE_REGEXP = /\A(?:[1-9]|[1-9]\d|100)\z/
                # Integers of 0 or greater
                THRESHOLD_REGEXP = /\A\d+\z/
                # Integers of 1 or greater
                SIZE_REGEXP = /\A[1-9]\d*\z/

                private_constant :PER_PAGE_REGEXP, :THRESHOLD_REGEXP, :SIZE_REGEXP

                configure do |config|
                  config.error_messages = YAML.safe_load_file(
                    File.join(Karafka::Web.gem_root, "config", "locales", "pro_errors.yml")
                  ).fetch("en").fetch("validations").fetch("settings_form")
                end

                required(:version) { |val| val.is_a?(String) && val.match?(/\A\d+\z/) }

                required(:changing_tools) do |val|
                  val.is_a?(Hash) &&
                    val.keys.all? { |key| Mcp::Server.changing_tool_names.include?(key) } &&
                    val.values.all? { |value| [true, false].include?(value) }
                end

                required(:messages_active) { |val| [nil, true, false].include?(val) }

                required(:commanding_active) { |val| [nil, true, false].include?(val) }
                required(:topics_management_active) { |val| [nil, true, false].include?(val) }

                # An empty value means the boot value applies again
                required(:internal_topics) { |val| [nil, "", true, false].include?(val) }
                required(:active_topics_cluster_lags_only) do |val|
                  [nil, "", true, false].include?(val)
                end

                required(:per_page) { |val| val.nil? || val == "" || val.match?(PER_PAGE_REGEXP) }
                required(:lso_threshold) do |val|
                  val.nil? || val == "" || val.match?(THRESHOLD_REGEXP)
                end
                required(:max_visible_payload_size) do |val|
                  val.nil? || val == "" || val.match?(SIZE_REGEXP)
                end
              end
            end
          end
        end
      end
    end
  end
end
