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
          module Explorer
            # Namespace for exporting (writing a message payload out) related components
            module Exporting
              # Normalizes a deserialized message payload so its JSON export is the same whether or
              # not ActiveSupport is loaded
              #
              # A custom deserializer can return values that JSON has no native form for. We convert
              # them here, before `Web::Json.generate`, so generation never falls back to `#to_json`
              # that ActiveSupport overrides and that fails with json 3 on ActiveSupport
              # 7.2.0-7.2.3 and 8.0:
              #   - `Time`, `DateTime` and `ActiveSupport::TimeWithZone` become ISO 8601 with
              #     milliseconds, instead of `#to_s` without Rails and ISO 8601 with it
              #   - `Float::NAN`, `Float::INFINITY` and `-Float::INFINITY` become `nil`, so the
              #     export does not fail
              #
              # @note Only branches that hold such a value are copied; the rest of the payload is
              #   returned as-is.
              #
              # @note Every hash and array of the payload is walked once, so the cost is linear in
              #   the payload size even when it repeats or contains itself.
              module Normalizer
                # Nesting limit of the json gem. Past it we stop walking, which keeps the recursion
                # shallower than the stack for a very deep payload and lets `Web::Json.generate`
                # raise `JSON::NestingError` on it, so the export gives 404 instead of a
                # `SystemStackError` escaping `SafeRunner` as 500
                MAX_DEPTH = 100

                class << self
                  # @param payload [Object] deserialized message payload
                  # @return [Object] payload with times as ISO 8601 and non-finite floats as nil
                  def call(payload)
                    convert(payload, 0, {}.compare_by_identity)
                  end

                  private

                  # @param value [Object] any value from the payload
                  # @param depth [Integer] nesting level of the value
                  # @param seen [Hash] containers already walked, compared by identity
                  # @return [Object] the value in its JSON-export form
                  def convert(value, depth, seen)
                    case value
                    when ::Time, ::DateTime
                      # `active_support/core_ext/time/calculations` patches `Time.===`, so with it
                      # loaded this also matches `ActiveSupport::TimeWithZone`
                      value.iso8601(3)
                    when ::Float
                      (value.nan? || value.infinite?) ? nil : value
                    when ::Hash
                      (depth >= MAX_DEPTH) ? value : convert_hash(value, depth, seen)
                    when ::Array
                      (depth >= MAX_DEPTH) ? value : convert_array(value, depth, seen)
                    else
                      value
                    end
                  end

                  # @param hash [Hash] payload hash
                  # @param depth [Integer] nesting level of the hash
                  # @param seen [Hash] containers already walked, compared by identity
                  # @return [Hash] hash with converted values, or the same hash when none changed
                  def convert_hash(hash, depth, seen)
                    return seen[hash] if seen.key?(hash)

                    # A walk that comes back here before we are done means the payload contains
                    # itself. It gets the hash unchanged, so nothing is copied and
                    # `Web::Json.generate` raises `JSON::NestingError` on it
                    seen[hash] = hash

                    copy = nil

                    hash.each do |key, value|
                      converted = convert(value, depth + 1, seen)
                      next if converted.equal?(value)

                      copy ||= hash.dup
                      copy[key] = converted
                    end

                    seen[hash] = copy || hash
                  end

                  # @param array [Array] payload array
                  # @param depth [Integer] nesting level of the array
                  # @param seen [Hash] containers already walked, compared by identity
                  # @return [Array] array with converted values, or the same array when none changed
                  def convert_array(array, depth, seen)
                    return seen[array] if seen.key?(array)

                    # Same as in `#convert_hash`
                    seen[array] = array

                    copy = nil

                    array.each_with_index do |value, index|
                      converted = convert(value, depth + 1, seen)
                      next if converted.equal?(value)

                      copy ||= array.dup
                      copy[index] = converted
                    end

                    seen[array] = copy || array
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
