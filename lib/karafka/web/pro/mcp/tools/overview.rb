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
          # Current processing state, the same as the counters of the Web UI dashboard
          class Overview < Base
            tool(
              "karafka_overview",
              <<~TEXT.tr("\n", " ").strip,
                Current totals over all consumer processes: processed messages, batches and jobs,
                errors, retries and dead messages since the counters started, plus the current
                total lag (in messages), busy and pending jobs, processes, workers, listeners,
                memory usage (kB) and utilization (% of the workers time). Use it to see whether
                anything is wrong, then karafka_health for lags or karafka_errors_list for errors.
                For changes over time use karafka_metrics.
              TEXT
              contract: Contracts::NoArguments.new
            )

            # @return [Array(String, String)] Web UI request of the matching page
            def ui_request
              ["GET", "/dashboard"]
            end

            private

            # @return [Hash] overview data
            def fetch
              state = Web::Ui::Models::ConsumersState.current!
              counters = Web::Ui::Models::Counters.new(state)

              {
                dispatched_at: state[:dispatched_at],
                schema_state: state[:schema_state],
                counters: counters.to_h.merge(pending: counters.pending)
              }
            end
          end
        end
      end
    end
  end
end
