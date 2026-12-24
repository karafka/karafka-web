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
  let(:app) { Karafka::Web::Pro::Ui::App }

  let(:no_processes) { "There Are No Karafka Consumer Processes" }
  let(:states_topic) { create_topic }
  let(:reports_topic) { create_topic }

  describe "#index" do
    context "when the state data is missing" do
      before do
        topics_config.consumers.states.name = states_topic

        get "consumers/controls"
      end

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end

    context "when there are no active consumers" do
      before do
        topics_config.consumers.reports.name = states_topic

        get "consumers/controls"
      end

      it do
        assert_ok
        refute_body(pagination)
        assert_body(breadcrumbs)
        assert_body(no_processes)
      end
    end

    context "when there are active consumers" do
      before { get "consumers/controls" }

      it do
        assert_ok
        refute_body(no_processes)
        refute_body(pagination)
        assert_body(breadcrumbs)
        assert_body("shinra:1:1")
        assert_body("/consumers/shinra:1:1/subscriptions")
        assert_body("running")
        assert_body("ID")
        assert_body("Performance")
        assert_body("Quiet All")
        assert_body("Stop All")
        assert_body("Trace")
      end

      context "when sorting" do
        before { get "consumers/controls?sort=id+desc" }

        it { assert_ok }
      end
    end

    context "when there are active embedded consumers" do
      before do
        topics_config.consumers.reports.name = reports_topic

        base_report = Fixtures.consumers_reports_json(symbolize_names: false)

        10.times do |i|
          id = "shinra:#{i}:#{i}"

          report = base_report.dup
          report["process"]["execution_mode"] = "embedded"

          produce(reports_topic, report.to_json, key: id)
        end

        get "consumers/controls"
      end

      it do
        assert_ok
        refute_body(no_processes)
        refute_body(pagination)
        assert_body(breadcrumbs)
        assert_body("shinra:1:1")
        assert_body("/consumers/shinra:1:1/subscriptions")
        assert_body("running")
        assert_body("ID")
        assert_body("Performance")
        assert_body("Quiet All")
        assert_body("Stop All")
        assert_body("Trace")
        assert_body('title="Supported only in standalone consumer processes"')
        assert_body('title="Supported only with standalone consumer processes"')
      end

      context "when sorting" do
        before { get "consumers/controls?sort=id+desc" }

        it { assert_ok }
      end
    end

    context "when there are active swarm consumers" do
      before do
        topics_config.consumers.reports.name = reports_topic

        base_report = Fixtures.consumers_reports_json(symbolize_names: false)

        10.times do |i|
          id = "shinra:#{i}:#{i}"

          report = base_report.dup
          report["process"]["execution_mode"] = "swarm"

          produce(reports_topic, report.to_json, key: id)
        end

        get "consumers/controls"
      end

      it do
        assert_ok
        refute_body(no_processes)
        refute_body(pagination)
        assert_body(breadcrumbs)
        assert_body("shinra:1:1")
        assert_body("/consumers/shinra:1:1/subscriptions")
        assert_body("running")
        assert_body("ID")
        assert_body("Performance")
        assert_body("Quiet All")
        assert_body("Stop All")
        assert_body("Trace")
        assert_body('title="Supported only in standalone consumer processes"')
        assert_body('title="Supported only with standalone consumer processes"')
      end

      context "when sorting" do
        before { get "consumers/controls?sort=id+desc" }

        it { assert_ok }
      end
    end

    context "when there are active consumers reported in a transactional fashion" do
      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.reports.name = reports_topic

        produce(states_topic, Fixtures.consumers_states_file, type: :transactional)
        produce(reports_topic, Fixtures.consumers_reports_file, type: :transactional)

        get "consumers/controls"
      end

      it do
        assert_ok
        refute_body(no_processes)
        refute_body(pagination)
        assert_body(breadcrumbs)
        assert_body("shinra:1:1")
        assert_body("/consumers/shinra:1:1/subscriptions")
        assert_body("running")
        assert_body("ID")
        assert_body("Performance")
        assert_body("Quiet All")
        assert_body("Stop All")
        assert_body("Trace")
      end
    end

    context "when there are more consumers that we fit in a single page" do
      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.reports.name = reports_topic

        data = Fixtures.consumers_states_json(symbolize_names: false)
        base_report = Fixtures.consumers_reports_json(symbolize_names: false)

        100.times do |i|
          id = "shinra:#{i}:#{i}"

          data["processes"][id] = {
            dispatched_at: 2_690_818_669.526_218,
            offset: i
          }

          report = base_report.dup
          report["process"]["id"] = id

          produce(reports_topic, report.to_json, key: id)
        end

        produce(states_topic, data.to_json)
      end

      context "when we visit first page" do
        before { get "consumers/controls" }

        it do
          assert_ok
          assert_body(pagination)
          assert_body("shinra:0:0")
          assert_body("shinra:1:1")
          assert_body("shinra:11:11")
          assert_body("shinra:12:12")
          assert_equal(125, body.scan("shinra:").size)
        end
      end

      context "when we visit second page" do
        before { get "consumers/controls?page=2" }

        it do
          assert_ok
          assert_body(pagination)
          assert_body("shinra:32:32")
          assert_body("shinra:34:34")
          assert_body("shinra:35:35")
          assert_body("shinra:35:35")
          assert_equal(125, body.scan("shinra:").size)
        end
      end

      context "when we go beyond available pages" do
        before { get "consumers/controls?page=100" }

        it do
          assert_ok
          assert_body(pagination)
          assert_body(no_meaningful_results)
          assert_equal(0, body.scan("shinra:").size)
        end
      end
    end

    # The default consumer process (shinra:1:1) is subscribed to the "default", "test2" and
    # "visits" topics and is tagged "#8cbff36". We exercise filtering on each allowed attribute,
    # both when it matches and when it does not.
    describe "filtering" do
      {
        "id" => { matching: "shinra", non_matching: "no-such-process" },
        "subscribed_topics" => { matching: "visits", non_matching: "no-such-topic" },
        "tags" => { matching: "8cbff36", non_matching: "no-such-tag" }
      }.each do |field, values|
        context "when filtering by the #{field} field" do
          context "when the value matches" do
            before do
              get_filtered("consumers/controls", field, values.fetch(:matching))
            end

            it "keeps the matching process" do
              assert_ok
              assert_body("shinra:1:1")
              # The selected field stays selected in the field dropdown
              assert_body(%(value="#{field}" selected))
            end
          end

          context "when the value does not match" do
            before do
              get_filtered("consumers/controls", field, values.fetch(:non_matching))
            end

            it "filters the process out" do
              assert_ok
              refute_body("shinra:1:1")
              # The filtering box stays rendered (so the filter can be adjusted or reset) and we
              # show the filter-specific empty state rather than the "no consumers at all" one
              assert_body('name="filter[value]"')
              assert_body("No results match your filter")
              refute_body(no_processes)
            end
          end
        end
      end

      context "when scoping to a field the value does not belong to" do
        # 'visits' is a subscribed topic, not part of the process id 'shinra:1:1', so scoping to
        # the id field must exclude it (proving the field scoping actually applies)
        before { get_filtered("consumers/controls", id: "visits") }

        it do
          assert_ok
          refute_body("shinra:1:1")
        end
      end

      context "when filtering with a plain keyword (no field selected)" do
        context "when it matches on any attribute" do
          before { get_filtered("consumers/controls", "8cbff36") }

          it do
            assert_ok
            assert_body("shinra:1:1")
          end
        end

        context "when it does not match anything" do
          before { get_filtered("consumers/controls", "nothing-matches-this-keyword") }

          it "filters everything out" do
            assert_ok
            refute_body("shinra:1:1")
            refute_body(no_processes)
          end
        end
      end

      context "when there are multiple processes" do
        before do
          topics_config.consumers.states.name = states_topic
          topics_config.consumers.reports.name = reports_topic

          states = Fixtures.consumers_states_json(symbolize_names: false)
          states["processes"] = {}
          base_report = Fixtures.consumers_reports_json(symbolize_names: false)

          %w[web-a:1:1 web-b:2:2].each_with_index do |id, index|
            states["processes"][id] = { "dispatched_at" => 2_690_818_669.526_218, "offset" => index }

            report = base_report.dup
            report["process"] = base_report["process"].merge("id" => id)

            produce(reports_topic, report.to_json, key: id)
          end

          produce(states_topic, states.to_json)
        end

        it "keeps only the process matching the filter" do
          get_filtered("consumers/controls", id: "web-a")

          assert_ok
          assert_body("web-a:1:1")
          refute_body("web-b:2:2")
        end

        it "expect more processes not to read the runtime settings more" do
          one = count_settings_reads({}) do
            get_filtered("consumers/controls", id: "web-a")

            refute_body("web-b:2:2")
          end

          both = count_settings_reads({}) do
            get "consumers/controls"

            assert_body("web-a:1:1")
            assert_body("web-b:2:2")
          end

          assert_operator(one, :>, 0)
          assert_equal(one, both)
        end
      end
    end
  end
end
