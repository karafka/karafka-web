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
          # Asks one consumer process to report its threads backtraces, as the Web UI Trace action
          class TraceProcess < ProcessCommand
            sends Commanding::Commands::Consumers::Trace

            tool(
              "karafka_trace_process",
              <<~TEXT.tr("\n", " ").strip,
                Asks one consumer process for the backtraces of all its threads, to see what it is
                doing or where it hangs. It does not affect the processing. The backtraces come as
                a reply: call karafka_command_results with the returned command_offset to read
                them. Take the process_id from karafka_processes or karafka_partitions.
              TEXT
              contract: Contracts::Process.new,
              operation: :produce,
              idempotent: true,
              properties: PROCESS_ID,
              required: %w[process_id]
            )
          end
        end
      end
    end
  end
end
