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
        module Tools
          # Publishes a message, as the Web UI Explorer publish action
          class PublishMessage < Base
            tool(
              "karafka_publish_message",
              <<~TEXT.tr("\n", " ").strip,
                Publishes a new message to a topic and returns the partition and offset it got.
                Consumers process it as any other message, so it cannot be undone. Without a
                partition, the key or the partitioner picks one.
              TEXT
              contract: Contracts::Publishing.new,
              operation: :produce,
              destructive: true,
              properties: {
                topic_name: { type: "string", description: "Topic to publish to" },
                payload: { type: "string", description: "Message payload" },
                key: { type: "string", description: "Message key" },
                partition: {
                  type: "integer",
                  minimum: 0,
                  description: "Target partition. Without it, the key or the partitioner picks one"
                },
                headers: {
                  type: "object",
                  additionalProperties: { type: "string" },
                  description: "Header names with their string values, without leading or trailing whitespace"
                },
                tombstone: { type: "boolean", description: "Publish a null payload" },
                skip_validation: {
                  type: "boolean",
                  description: "Skip the payload consistency check of the Web UI"
                }
              },
              required: %w[topic_name]
            )

            # The messages policy must allow it, as for the Web UI action
            def authorize!
              return if ::Karafka::Web.config.ui.policies.messages.publish?(topic_name)

              deny!("The messages policy denies publishing to this topic")
            end

            # @return [Array<String>] the target topic
            def topics
              [topic_name]
            end

            # @return [Array(String, String)] Web UI request of the matching action
            def ui_request
              ["POST", "/explorer/messages/#{topic_name}/publish"]
            end

            private

            # @return [Hash] delivery details
            def fetch
              form = Ui::Lib::Explorer::Publishing::Normalizer.call(
                payload: @arguments.fetch(:payload, ""),
                key: @arguments.fetch(:key, ""),
                partition: @arguments.fetch(:partition, "").to_s,
                headers: headers,
                tombstone: @arguments[:tombstone].to_s,
                skip_validation: @arguments[:skip_validation].to_s
              )

              validate_form(
                Ui::Lib::Explorer::Publishing::Contracts::Form,
                form.merge(partitions_count: partitions_count, topic: topic_name)
              )

              delivery = Ui::Lib::Explorer::Publishing::Dispatcher.new(
                Ui::Lib::Explorer::Publishing::Transform.call(topic_name, form)
              ).call

              { topic_name: delivery.topic, partition: delivery.partition, offset: delivery.offset }
            end

            # @return [Integer] partitions count of the topic
            # @raise [Errors::Mcp::NoDataError] when the topic does not exist
            def partitions_count
              Ui::Models::Cluster::Topic.partitions_count(topic_name)
            rescue Errors::Ui::NotFoundError
              raise Errors::Mcp::NoDataError, "Topic #{topic_name} does not exist"
            end

            # @return [String]
            def topic_name
              @arguments.fetch(:topic_name)
            end

            # @return [String] headers as the Web UI form has them, one "name: value" per line
            def headers
              @arguments.fetch(:headers, {}).map { |name, value| "#{name}: #{value}" }.join("\n")
            end
          end
        end
      end
    end
  end
end
