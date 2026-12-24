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
          # Runs a recurring task now, as the Web UI task Trigger action
          class TriggerRecurringTask < RecurringTaskCommand
            sends :trigger

            tool(
              "karafka_trigger_recurring_task",
              <<~TEXT.tr("\n", " ").strip,
                Runs one recurring task now, on top of its schedule. Take the task_id from
                karafka_recurring_tasks. It runs asynchronously: the task ran when its
                previous_run_at in karafka_recurring_tasks moves.
              TEXT
              contract: Contracts::RecurringTask.new,
              operation: :produce,
              destructive: true,
              properties: TASK_ID,
              required: %w[task_id]
            )
          end
        end
      end
    end
  end
end
