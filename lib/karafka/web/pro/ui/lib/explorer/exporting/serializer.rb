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
              # that ActiveSupport overrides and that fails with json 3:
              #   - `Time`, `DateTime` and `ActiveSupport::TimeWithZone` become ISO 8601 with
              #     milliseconds, instead of `#to_s` without Rails and ISO 8601 with it
              #   - `Float::NAN`, `Float::INFINITY` and `-Float::INFINITY` become `nil`, so the
              #     export does not fail
              #
              # @note Only branches that hold such a value are copied; the rest of the payload is
              #   returned as-is.
              module Serializer
                class << self
                  # @param payload [Object] deserialized message payload
                  # @return [Object] payload with times as ISO 8601 and non-finite floats as nil
                  def call(payload)
                    convert(payload)
                  end

                  private

                  # @param value [Object] any value from the payload
                  # @return [Object] the value in its JSON-export form
                  def convert(value)
                    case value
                    when ::Time, ::DateTime
                      value.iso8601(3)
                    when ::Float
                      (value.nan? || value.infinite?) ? nil : value
                    when ::Hash
                      convert_hash(value)
                    when ::Array
                      convert_array(value)
                    else
                      time_with_zone?(value) ? value.iso8601(3) : value
                    end
                  end

                  # @param hash [Hash] payload hash
                  # @return [Hash] hash with converted values, or the same hash when none changed
                  def convert_hash(hash)
                    copy = nil

                    hash.each do |key, value|
                      converted = convert(value)

                      if converted.equal?(value)
                        copy[key] = value if copy
                      else
                        copy ||= hash.dup
                        copy[key] = converted
                      end
                    end

                    copy || hash
                  end

                  # @param array [Array] payload array
                  # @return [Array] array with converted values, or the same array when none changed
                  def convert_array(array)
                    copy = nil

                    array.each_with_index do |value, index|
                      converted = convert(value)

                      if converted.equal?(value)
                        copy[index] = value if copy
                      else
                        copy ||= array.dup
                        copy[index] = converted
                      end
                    end

                    copy || array
                  end

                  # ActiveSupport is optional, so its time wrapper is only matched when it is loaded
                  #
                  # @param value [Object] any value from the payload
                  # @return [Boolean] is it an `ActiveSupport::TimeWithZone`
                  def time_with_zone?(value)
                    defined?(::ActiveSupport::TimeWithZone) && value.is_a?(::ActiveSupport::TimeWithZone)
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
