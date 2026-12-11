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
        # Namespace for MCP server contracts
        module Contracts
          # Makes sure the MCP server config is valid
          class Config < ::Karafka::Contracts::Base
            configure do |config|
              config.error_messages = YAML.safe_load_file(
                File.join(Karafka::Web.gem_root, "config", "locales", "pro_errors.yml")
              ).fetch("en").fetch("validations").fetch("config")
            end

            nested(:topics) do
              nested(:mcp_audit) do
                required(:name) do |val|
                  val.is_a?(String) && ::Karafka::Contracts::TOPIC_REGEXP.match?(val)
                end

                required(:config) do |val|
                  val.is_a?(Hash) && !val.empty? && val.keys.all?(Symbol)
                end
              end
            end

            nested(:mcp) do
              required(:web_ui_path) do |val|
                val.is_a?(String) && (val.empty? || val.match?(%r{\A/.*[^/]\z}))
              end

              required(:changing_tools) do |val|
                if val.is_a?(Symbol)
                  Presets.exists?(val)
                else
                  val.is_a?(Array) && val.all? { |name| Server.changing_tool_names.include?(name) }
                end
              end

              nested(:audit) do
                required(:actor) { |val| val.nil? || val.respond_to?(:call) }
                required(:fail_closed_reads) { |val| [true, false].include?(val) }
              end

              nested(:messages) do
                required(:active) { |val| [true, false].include?(val) }
              end
            end
          end
        end
      end
    end
  end
end
