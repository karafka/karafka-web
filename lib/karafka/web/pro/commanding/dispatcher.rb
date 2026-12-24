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
      module Commanding
        # Dispatcher for sending commanding related messages. Those can be:
        # - command (do something)
        # - result (you wanted me to get you some info, here it is)
        #
        # Dispatcher requires Web UI to have a producer
        class Dispatcher
          # What schema do we have in current Karafka version for commands dispatches
          SCHEMA_VERSION = "1.2.0"

          # Types of messages we dispatch to the commands topic
          TYPES = %w[request acceptance result].freeze

          class << self
            # Dispatches the command request
            #
            # @param command_name [String, Symbol] name of the command we want to deal with in the
            #   process
            # @param params [Hash] hash with extra command params that some commands may use.
            # @param matchers [Hash] hash with matching criteria for filtering which processes
            #   should handle this command.
            def request(command_name, params = {}, matchers: {})
              produce_request(
                {
                  schema_version: SCHEMA_VERSION,
                  type: "request",
                  # UUID to uniquely identify this command instance
                  id: SecureRandom.uuid,
                  # Name is auto-generated and required. Should not be changed
                  command: params.merge(name: command_name),
                  dispatched_at: Time.now.to_f,
                  matchers: matchers
                }
              )
            end

            # Dispatches the acceptance info. Indicates that a command was received and appropriate
            # action will be taken but async. Useful for commands that may not take immediate
            # actions upon receiving a command.
            #
            # @param command_name [String, Symbol] command that triggered this result
            # @param process_id [String] related process id
            # @param params [Hash] input command params (or empty hash if none)
            def acceptance(command_name, process_id, params = {})
              produce_reply(
                process_id,
                "acceptance",
                {
                  schema_version: SCHEMA_VERSION,
                  type: "acceptance",
                  id: SecureRandom.uuid,
                  command: params.merge(name: command_name),
                  dispatched_at: Time.now.to_f,
                  process: {
                    id: process_id
                  }
                }
              )
            end

            # Dispatches the result request
            #
            # @param command_name [String, Symbol] command that triggered this result
            # @param process_id [String] related process id
            # @param result [Object] anything that can be the result of the command execution
            def result(command_name, process_id, result)
              produce_reply(
                process_id,
                "result",
                {
                  schema_version: SCHEMA_VERSION,
                  type: "result",
                  id: SecureRandom.uuid,
                  command: {
                    name: command_name
                  },
                  result: result,
                  dispatched_at: Time.now.to_f,
                  process: {
                    id: process_id
                  }
                }
              )
            end

            private

            # @return [::WaterDrop::Producer] producer that gets a broker confirmation. All the
            #   messages of the commands topic use it: librdkafka keeps the acks a topic was first
            #   used with, so one `acks: 0` reply would leave the later requests of this process
            #   unconfirmed and without an offset
            def producer
              Karafka::Web.producers.acked
            end

            # @return [String] consumers commands topic
            def commands_topic
              ::Karafka::Web.config.topics.consumers.commands.name
            end

            # Produces a command request message. Request messages are broadcast to all processes
            # and do not require a specific process_id since filtering is done via matchers.
            #
            # @param payload [Hash] hash with payload
            def produce_request(payload)
              serialized = Web::Serialization::Serializer.new.call(payload)

              producer.produce_async(
                topic: commands_topic,
                partition: 0,
                payload: serialized[:payload],
                headers: serialized[:headers].merge("type" => "request")
              )
            end

            # Produces a reply message (acceptance or result). Reply messages include
            # the process_id as the Kafka key for routing and identification.
            #
            # @param process_id [String] related process id
            # @param type [String] type of the reply ('acceptance' or 'result')
            # @param payload [Hash] hash with payload
            def produce_reply(process_id, type, payload)
              serialized = Web::Serialization::Serializer.new.call(payload)

              producer.produce_async(
                topic: commands_topic,
                key: process_id,
                partition: 0,
                payload: serialized[:payload],
                headers: serialized[:headers].merge("type" => type)
              )
            end
          end
        end
      end
    end
  end
end
