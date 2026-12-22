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
        # The one place every changing tool goes through before it acts. It keeps the topics Karafka
        # and the Web UI own out of reach of the MCP tools, so agents cannot alter their own trail,
        # enable tools for themselves, nor write (or replay) commands that they have no tool for
        module Guard
          # Kinds of changes a changing tool can make to a topic
          OPERATIONS = %i[
            delete_topic
            repartition_topic
            produce
            delete_records
            alter_configs
            reset_offsets
          ].freeze

          class << self
            # @param tool [Tools::Base] changing tool instance with validated arguments
            # @raise [Errors::Mcp::PolicyDeniedError] when the tool would change an internal topic
            #   or does not name the topics it changes
            def check!(tool)
              operation = tool.class.operation

              unless OPERATIONS.include?(operation)
                raise Errors::Mcp::PolicyDeniedError, "Unknown change operation: #{operation}"
              end

              topics = tool.topics

              if !topics.is_a?(Array) || topics.empty?
                raise Errors::Mcp::PolicyDeniedError, "Changing tool does not name the topics it changes"
              end

              if topics.include?(::Karafka::Web.config.topics.trails.name)
                raise Errors::Mcp::PolicyDeniedError, "The trails topic cannot be changed through MCP"
              end

              if topics.include?(::Karafka::Web.config.topics.settings.name)
                raise Errors::Mcp::PolicyDeniedError, "The settings topic cannot be changed through MCP"
              end

              # Commanding tools build the commands themselves, so they may write them
              return if tool.class.dispatches_commands? && (topics - commands_topics).empty?

              internal = topics.find { |topic| internal?(topic) }

              return unless internal

              raise Errors::Mcp::PolicyDeniedError, "Topic #{internal} is internal to Karafka and " \
                "cannot be changed through MCP"
            end

            private

            # @param topic [String] topic name
            # @return [Boolean] is it a topic of Kafka, Karafka or the Web UI and not of the users
            def internal?(topic)
              topic.start_with?("__") ||
                web_topics.include?(topic) ||
                recurring_tasks_topics.include?(topic) ||
                scheduled_messages_topics.include?(topic)
            end

            # @return [Array<String>] topics the commanding tools write their commands to
            def commands_topics
              [
                ::Karafka::Web.config.topics.consumers.commands.name,
                ::Karafka::App.config.recurring_tasks.topics.schedules.name
              ]
            end

            # @return [Array<String>] topics of the Web UI
            def web_topics
              topics = ::Karafka::Web.config.topics
              consumers = topics.consumers

              [
                topics.errors,
                topics.trails,
                topics.settings,
                consumers.reports,
                consumers.states,
                consumers.metrics,
                consumers.commands
              ].map(&:name)
            end

            # @return [Array<String>] topics of the recurring tasks
            def recurring_tasks_topics
              topics = ::Karafka::App.config.recurring_tasks.topics

              [topics.schedules.name, topics.logs.name]
            end

            # @return [Array<String>] routed scheduled messages topics with their states topics
            def scheduled_messages_topics
              postfix = ::Karafka::App.config.scheduled_messages.states_postfix

              Ui::Lib::Routing
                .consumer_groups
                .flat_map { |group| group.topics.to_a }
                .select(&:scheduled_messages?)
                .flat_map { |topic| [topic.name, "#{topic.name}#{postfix}"] }
            end
          end
        end
      end
    end
  end
end
