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
        # Settings of the settings topic. Pro injects them as `topics.settings`, so OSS has no
        # such topic
        class Config
          extend ::Karafka::Core::Configurable

          setting :name, default: "karafka_settings"

          # Single-key compacted topic; only the most recent settings document matters. Same
          # last-record floor reasoning as the consumers states topic
          setting :config, default: {
            "cleanup.policy": "compact",
            "retention.ms": 31 * 24 * 60 * 60 * 1_000, # 1 month, last-record floor
            "segment.ms": 6 * 60 * 60 * 1_000, # 6 hours
            "segment.bytes": 104_857_600, # 100MB
            "max.compaction.lag.ms": 7 * 24 * 60 * 60 * 1_000 # 7 days
          }

          configure
        end
      end
    end
  end
end
