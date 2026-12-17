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
            module Search
              module Matchers
                # Checks for phrase existence in the raw payload
                # If raw payload has a `zlib` header, it tries to decompress it
                # (without de-serializing). We decompress because internal web ui topics (including
                # errors topic) use Ruby specific zlib compression.
                #
                # @note It is case sensitive
                # @note Ignores encoding issues
                # @note Decompresses if zlib is used
                class RawPayloadIncludes < Base
                  def initialize
                    super
                    @deserializer = Web::Serialization::Deserializer.new
                  end

                  # @param message [Karafka::Messages::Message]
                  # @param phrase [String]
                  # @return [Boolean] does message raw payload contain the phrase
                  def call(message, phrase)
                    # raw payload can be nil for tombstone events
                    return false unless message.raw_payload

                    build_matchable_payload(message).include?(phrase)
                  # String matching on compressed data may fail
                  rescue Encoding::CompatibilityError
                    false
                  end

                  private

                  # Checks whether decompression is needed and if yes does it. Does not deserialize
                  #   the payload itself.
                  # @param message [Karafka::Messages::Message]
                  # @return [String] decompressed payload
                  def build_matchable_payload(message)
                    @deserializer.decompress(message.raw_payload, message.raw_headers)
                  rescue Zlib::Error
                    message.raw_payload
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
