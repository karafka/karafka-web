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
        # Writes one audit record per `tools/call` to the trails topic, so users can review
        # what agents did. Changing tools also get an intent record written before they act
        class Audit
          include ::Karafka::Core::Helpers::Time

          # Version of the audit record format
          SCHEMA_VERSION = "1.0.0"

          # Names the writer of the records in the shared trails topic
          SOURCE = "mcp"

          # Keys with these in their names hold credentials and are never written
          SECRET_SCOPES = %w[
            sasl
            ssl
          ].freeze

          # Longer strings are cut so a record stays small
          MAX_STRING_SIZE = 1_024

          # Longer arrays and hashes are cut so a record stays small
          MAX_ITEMS = 50

          # Arguments bigger than this once serialized are written only as a cut preview
          MAX_ARGUMENTS_SIZE = 16_384

          # Longer strings are left out of the result summary
          MAX_SUMMARY_STRING_SIZE = 128

          private_constant(
            :SOURCE,
            :SECRET_SCOPES,
            :MAX_STRING_SIZE,
            :MAX_ITEMS,
            :MAX_ARGUMENTS_SIZE,
            :MAX_SUMMARY_STRING_SIZE
          )

          # @param env [Hash] Rack env of the MCP request
          def initialize(env)
            @env = env
          end

          # Writes the record of a changing tool call before it acts
          #
          # @param call_id [String] id shared by all the records of one call
          # @param tool [String, nil] tool name
          # @param arguments [Object] tool arguments
          # @return [Boolean] true when the record was written with full acks. False also when
          #   the actor callable failed: a changing tool does not act on behalf of nobody, and the
          #   refused attempt is written as rejected instead
          def intent(call_id, tool, arguments)
            payload = record("intent", call_id, tool, arguments)

            return write(payload, sync: true) unless @actor_failed

            result(
              call_id,
              tool,
              arguments,
              outcome: "rejected",
              error: "Actor could not be resolved",
              sync: true
            )

            false
          end

          # Writes the record with the call outcome
          #
          # @param call_id [String] id shared by all the records of one call
          # @param tool [String, nil] tool name
          # @param arguments [Object] tool arguments
          # @param outcome [String] `ok`, `tool_error`, `exception` or `rejected`
          # @param sync [Boolean] should we wait for the write with full acks
          # @param started_at [Float, nil] monotonic time the tool started at
          # @param error [String, nil] tool error message, rejection reason or exception class
          # @param summary [Hash, nil] short summary of the tool result
          # @return [Boolean] true when the record was written (or handed over when async). False
          #   for a sync write when the actor callable failed, so fail closed reads refuse it
          def result(
            call_id,
            tool,
            arguments,
            outcome:,
            sync:,
            started_at: nil,
            error: nil,
            summary: nil
          )
            payload = record("result", call_id, tool, arguments).merge(
              outcome: outcome,
              error: sanitize(error),
              duration: started_at ? (monotonic_now - started_at).round(2) : nil,
              summary: summary
            )

            written = write(payload, sync: sync)

            written && !(sync && @actor_failed)
          end

          # @param data [Object] structured content of a tool result
          # @return [Hash, nil] counts of the listed items and short scalar values. Top-level fields
          #   listed in `untrusted_fields` hold the monitored data (e.g. message keys and payloads)
          #   and are never copied
          def summarize(data)
            return nil unless data.is_a?(Hash)

            untrusted = Array(data[:untrusted_fields]).map(&:to_s)

            data.each_with_object({}) do |(key, value), summary|
              next if untrusted.include?(key.to_s)

              case value
              when Array
                summary[key] = value.size
              when Numeric, true, false
                summary[key] = value
              when String
                summary[key] = value if value.size <= MAX_SUMMARY_STRING_SIZE
              end
            end
          end

          private

          # @param type [String] record type
          # @param call_id [String]
          # @param tool [String, nil]
          # @param arguments [Object]
          # @return [Hash] fields common to all the records
          def record(type, call_id, tool, arguments)
            {
              schema_version: SCHEMA_VERSION,
              id: SecureRandom.uuid,
              source: SOURCE,
              call_id: call_id,
              type: type,
              dispatched_at: float_now,
              action: sanitize(tool),
              arguments: arguments_record(arguments),
              actor: actor
            }
          end

          # @param payload [Hash]
          # @param sync [Boolean]
          # @return [Boolean] true when written
          def write(payload, sync:)
            message = {
              topic: ::Karafka::Web.config.topics.trails.name,
              key: payload[:call_id],
              payload: Web::Json.generate(payload)
            }

            # Both go through the `acks: all` producer, only the read tools do not wait. librdkafka
            # keeps the acks a topic was first used with, so one `acks: 0` record of a read tool
            # would leave all the later intents of this process unconfirmed
            producer = ::Karafka::Web.producers.fully_acked

            sync ? producer.produce_sync(**message) : producer.produce_async(**message)

            true
          rescue => e
            report(e)

            false
          end

          # @return [Object] who called, from the configured callable or from the request. When
          #   the callable raises, the request details with the error class
          def actor
            return @actor if @actor

            @actor = sanitize(::Karafka::Web.config.mcp.audit.actor&.call(@env)) || request_actor
          rescue => e
            @actor_failed = true
            report(e)

            @actor = request_actor.merge(actor_error: e.class.name)
          end

          # @return [Hash] remote IP and User-Agent of the request
          def request_actor
            {
              remote_ip: sanitize(@env["REMOTE_ADDR"]),
              user_agent: sanitize(@env["HTTP_USER_AGENT"])
            }
          end

          # @param arguments [Object]
          # @return [Object] sanitized arguments, or a cut preview of them when they are too big
          def arguments_record(arguments)
            sanitized = sanitize(arguments)
            serialized = Web::Json.generate(sanitized)

            return sanitized if serialized.bytesize <= MAX_ARGUMENTS_SIZE

            {
              truncated: true,
              size: serialized.bytesize,
              preview: serialized.byteslice(0, MAX_STRING_SIZE).scrub("")
            }
          end

          # @param error [Exception]
          def report(error)
            ::Karafka.monitor.instrument(
              "error.occurred",
              error: error,
              caller: self,
              type: "web.mcp.audit.error"
            )
          end

          # @param value [Object]
          # @return [Object] value with credentials masked, long values cut and strings converted
          #   to UTF-8, so it can be converted to JSON. Binary strings (Rack header values) are
          #   read as UTF-8, other encodings are transcoded
          def sanitize(value)
            case value
            when Hash
              value.first(MAX_ITEMS).to_h do |key, nested|
                if SECRET_SCOPES.any? { |scope| key.to_s.include?(scope) }
                  [sanitize(key), "***"]
                else
                  [sanitize(key), sanitize(nested)]
                end
              end
            when Array
              value.first(MAX_ITEMS).map { |item| sanitize(item) }
            when String
              value = if value.encoding == Encoding::BINARY
                value.dup.force_encoding(Encoding::UTF_8).scrub
              else
                value.encode(Encoding::UTF_8, invalid: :replace, undef: :replace).scrub
              end

              (value.size > MAX_STRING_SIZE) ? "#{value[0, MAX_STRING_SIZE]}..." : value
            else
              value
            end
          end
        end
      end
    end
  end
end
