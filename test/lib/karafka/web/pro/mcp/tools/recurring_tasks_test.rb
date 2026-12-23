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
describe_current do
  let(:result) { described_class.new(arguments).call }
  let(:arguments) { {} }
  let(:structured) { result.fetch(:structuredContent) }
  let(:schedules_topic) { create_topic }
  let(:schedules_config) { Karafka::App.config.recurring_tasks.topics.schedules }
  let(:original_name) { schedules_config.name }

  before do
    original_name
    schedules_config.name = schedules_topic
    draw_routes { recurring_tasks(true) }
  end

  after { schedules_config.name = original_name }

  context "when there is a schedule" do
    before do
      produce(
        schedules_topic,
        Fixtures.recurring_tasks_schedules_msg("only_enabled"),
        key: "state:schedule"
      )
    end

    it "returns the ids that karafka_trigger_recurring_task takes" do
      refute(result[:isError])

      task = structured.fetch(:tasks).find { |details| details[:task_id] == "test1" }

      assert(task[:enabled])
      assert_kind_of(String, task[:cron])
      assert_kind_of(Integer, task[:next_run_at])
      assert_equal(structured[:tasks].size, structured[:total_count])
    end

    context "when a task never ran" do
      before do
        Karafka::Web::Pro::Ui::Models::RecurringTasks::Task.any_instance.stubs(:previous_time).returns(0)
      end

      it { assert(structured.fetch(:tasks).all? { |task| task[:previous_run_at].nil? }) }
    end
  end

  context "when there is no schedule" do
    it do
      assert(result[:isError])
      assert_includes(result.dig(:content, 0, :text), "no recurring tasks schedule")
    end
  end
end
