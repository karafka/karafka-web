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
          # Recurring tasks of the current schedule, as on the Web UI recurring tasks schedule page
          class RecurringTasks < Base
            include Listing

            tool(
              "karafka_recurring_tasks",
              <<~TEXT.tr("\n", " ").strip,
                Lists the recurring (cron) tasks of the current schedule: task id, cron expression, whether
                it is enabled and its previous and next run as unix seconds (previous_run_at is null when it
                never ran). Use it to find the task_id for karafka_trigger_recurring_task and, after a
                trigger, to check that previous_run_at moved.
              TEXT
              contract: Contracts::Listing.new,
              properties: LIMIT_PROPERTIES
            )

            # @return [Array(String, String)] Web UI request of the matching page
            def ui_request
              ["GET", "/recurring_tasks/schedule"]
            end

            private

            # @return [Hash] schedule data
            def fetch
              schedule = Ui::Models::RecurringTasks::Schedule.current

              unless schedule
                raise Errors::Mcp::NoDataError, "There is no recurring tasks schedule. The application does " \
                  "not use recurring tasks or no process has published the schedule yet"
              end

              {
                schedule_version: schedule.schedule_version,
                dispatched_at: schedule.dispatched_at,
                **list(:tasks, schedule.tasks.map { |task| serialize(task) })
              }
            end

            # @param task [Ui::Models::RecurringTasks::Task]
            # @return [Hash] task details
            def serialize(task)
              {
                task_id: task.id,
                cron: task.cron,
                enabled: task.enabled?,
                previous_run_at: task.previous_time.zero? ? nil : task.previous_time,
                next_run_at: task.next_time
              }
            end
          end
        end
      end
    end
  end
end
