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
        # Reads and writes the settings document of the settings topic. Each process caches the
        # read for a minute, so a change reaches the other processes within that time
        module Store
          extend ::Karafka::Core::Helpers::Time

          # Version of the settings document format
          SCHEMA_VERSION = "2.0.0"

          # Version of the format of the settings change records in the trails topic
          TRAIL_SCHEMA_VERSION = "1.0.0"

          # Key of every settings record, so compaction keeps only the latest document
          KEY = "settings"

          # How long (in ms) a read document is used before the topic is read again
          TTL = 60_000

          # Document used when the topic has no record yet: no runtime changes
          EMPTY = { version: 0, settings: {} }.freeze

          # Names the writer of the records in the shared trails topic
          SOURCE = "settings"

          # Guards the cached document, read by many web server threads
          MUTEX = Mutex.new

          private_constant :KEY, :TTL, :EMPTY, :SOURCE, :MUTEX

          @document = nil
          @read_at = nil
          @last_valid = nil

          class << self
            # @return [Hash, false, nil] latest settings document, false when it cannot be read or
            #   is not valid, nil when the runtime settings are off
            def current
              return nil unless ::Karafka::Web.config.ui.settings.active

              MUTEX.synchronize do
                if @read_at.nil? || monotonic_now - @read_at > TTL
                  @document = read
                  @read_at = monotonic_now
                  @last_valid = @document if @document
                end

                @document
              end
            end

            # @return [Hash, false, nil] settings document to apply: the latest one or, when it
            #   cannot be read, the last valid one this process knows, so a Kafka failure does not
            #   turn back on what the settings turned off. False when this process never read a
            #   valid one, nil when the runtime settings are off
            def applied
              document = current

              return document unless document == false

              MUTEX.synchronize { @last_valid || false }
            end

            # Drops the cached document, so the next read gets the latest one from the topic
            def clear
              MUTEX.synchronize { @read_at = nil }
            end

            # Drops the cached document and the last valid one
            def reset
              MUTEX.synchronize do
                @read_at = nil
                @last_valid = nil
              end
            end

            # Saves new settings when nobody changed them since they were read. The change is
            # written to the trails topic first and the settings are not saved without it
            #
            # @param settings [Hash] namespaced settings to save
            # @param version [Integer] version of the document the settings were based on
            # @param actor [Hash] who made the change
            # @raise [Errors::Settings::UnavailableError] when the settings cannot be read
            # @raise [Errors::Settings::ConflictError] when the version is not the latest one
            def save(settings, version, actor)
              latest = read

              raise Errors::Settings::UnavailableError unless latest
              raise Errors::Settings::ConflictError unless latest[:version] == version

              document = {
                schema_version: SCHEMA_VERSION,
                version: version + 1,
                updated_at: float_now,
                actor: actor,
                settings: settings
              }

              trail(latest, document)

              ::Karafka::Web.producers.fully_acked.produce_sync(
                topic: ::Karafka::Web.config.topics.settings.name,
                key: KEY,
                payload: Web::Json.generate(document)
              )

              MUTEX.synchronize { @last_valid = document }
            ensure
              clear
            end

            private

            # @return [Hash, false] latest document, the empty one when there is no record, false
            #   when the topic cannot be read or the record is not valid
            def read
              message = ::Karafka::Admin.read_topic(
                ::Karafka::Web.config.topics.settings.name,
                0,
                # The last one can be a transaction commit marker
                2
              ).last

              return EMPTY unless message

              document = Web::Serialization::Deserializer.new.call(message)

              valid?(document) ? document : false
            rescue Rdkafka::RdkafkaError, Rdkafka::Config::ConfigError, Web::Json::ParserError,
              Zlib::Error
              false
            end

            # @param document [Object] deserialized record
            # @return [Boolean] is it a settings document this version understands
            def valid?(document)
              return false unless document.is_a?(Hash)
              return false unless document[:schema_version] == SCHEMA_VERSION
              return false unless document[:version].is_a?(Integer)

              settings = document[:settings]

              return false unless settings.is_a?(Hash)

              mcp = settings.fetch(:mcp, {})

              return false unless mcp.is_a?(Hash)

              disabled = mcp.fetch(:disabled_changing_tools, [])
              messages = mcp.fetch(:messages, {})

              return false unless disabled.is_a?(Array) && disabled.all?(String)
              return false unless messages.is_a?(Hash)

              [nil, true, false].include?(messages[:active])
            end

            # Writes the change to the trails topic with full acks
            #
            # @param previous [Hash] document before the change
            # @param document [Hash] document after the change
            def trail(previous, document)
              id = SecureRandom.uuid

              ::Karafka::Web.producers.fully_acked.produce_sync(
                topic: ::Karafka::Web.config.topics.trails.name,
                key: id,
                payload: Web::Json.generate(
                  schema_version: TRAIL_SCHEMA_VERSION,
                  id: id,
                  source: SOURCE,
                  call_id: id,
                  type: "change",
                  dispatched_at: document[:updated_at],
                  action: "settings.update",
                  arguments: {
                    version: document[:version],
                    from: previous[:settings],
                    to: document[:settings]
                  },
                  actor: document[:actor]
                )
              )
            end
          end
        end
      end
    end
  end
end
