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
        module Matchers
          # Matcher that checks if the matchers field has a shape the other matchers can read:
          # a hash or nothing. A foreign or hand-made message can carry an Array or a scalar
          # here, on which the matchers that read it raise in their dig. This is a required
          # matcher that always applies.
          class MatchersShape < Base
            # Required matcher - checked after the message type, the payload shape and the
            # schema version, so it never reads the payload of a message those skip
            self.priority = 3

            # @return [Boolean] true if the matchers field can be read by the other matchers
            def matches?
              matchers = message.payload[:matchers]
              matchers.nil? || matchers.is_a?(Hash)
            end
          end
        end
      end
    end
  end
end
