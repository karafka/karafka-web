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
    context "when we open a consumers root" do
      before { get "consumers" }

      it "expect to redirect to overview page" do
        assert_equal(302, response.status)
        assert_includes(response.headers["location"], "consumers/overview")
      end
    end

    context "when the state data is missing" do
      before do
        topics_config.consumers.states.name = states_topic

        get "consumers/overview"
      end

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end

    context "when there are no active consumers" do
      before do
        topics_config.consumers.reports.name = states_topic

        get "consumers/overview"
      end

      it do
        refute_body("Pro Feature")
        assert_ok
        assert_body(breadcrumbs)
        refute_body(pagination)
        assert_body(no_processes)
      end
    end

    context "when commanding is disabled" do
      before do
        Karafka::Web.config.commanding.active = false

        get "consumers/overview"
      end

      after { Karafka::Web.config.commanding.active = true }

      it do
        assert_ok
        assert_body("Commands")
        assert_body("Controls")
        refute_body("Pro Feature")
      end

      it "expect to show Controls and Commands tabs in disabled state without links" do
        assert_equal(2, body.scan('class="custom-tab disabled cursor-default"').size)
        assert_body('title="Commanding is disabled in the Web UI configuration"')
        refute_body('href="/consumers/controls"')
        refute_body('href="/consumers/commands"')
      end
    end

    context "when commanding is enabled" do
      before do
        Karafka::Web.config.commanding.active = true

        get "consumers/overview"
      end

      it do
        assert_ok
        assert_body("Controls")
        assert_body("Commands")
      end

      it "expect to show Controls and Commands tabs without disabled state" do
        refute_body("custom-tab disabled")
        assert_body('href="/consumers/controls"')
        assert_body('href="/consumers/commands"')
      end
    end

    context "when there are active consumers" do
      before { get "consumers/overview" }

      it do
        assert_ok
        assert_body(breadcrumbs)
        refute_body(no_processes)
        refute_body(pagination)
        assert_body("246 MB")
        assert_body("shinra:1:1")
        assert_body("/consumers/shinra:1:1/subscriptions")
        assert_body("2690818651.82293")
      end

      context "when sorting" do
        before { get "consumers/overview?sort=id+desc" }

        it { assert_ok }
      end
    end

    context "when there are active consumers with many partitions assigned" do
      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.reports.name = reports_topic

        report = Fixtures.consumers_reports_json
        scope = report[:consumer_groups][:example_app6_app][:subscription_groups][:c4ca4238a0b9_0]
        base = scope[:topics][:default][:partitions]

        50.times { |i| base[i + 1] = base[:"0"].dup.merge(id: i + 1) }

        produce(states_topic, Fixtures.consumers_states_file)
        produce(reports_topic, report.to_json)

        get "consumers/overview"
      end

      it do
        assert_ok
        assert_body("0-50")
        assert_body("default-[0-50] (51 partitions total)")
        assert_body(breadcrumbs)
        refute_body(no_processes)
        refute_body(pagination)
        assert_body("246 MB")
        assert_body("shinra:1:1")
        assert_body("/consumers/shinra:1:1/subscriptions")
        assert_body("2690818651.82293")
      end
    end

    context "when there are active consumers reported in a transactional fashion" do
      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.reports.name = reports_topic

        produce(states_topic, Fixtures.consumers_states_file, type: :transactional)
        produce(reports_topic, Fixtures.consumers_reports_file, type: :transactional)

        get "consumers/overview"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        refute_body(no_processes)
        refute_body(pagination)
        assert_body("246 MB")
        assert_body("shinra:1:1")
        assert_body("/consumers/shinra:1:1/subscriptions")
        assert_body("2690818651.82293")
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
        before { get "consumers/overview" }

        it do
          assert_ok
          assert_body(pagination)
          assert_body("shinra:0:0")
          assert_body("shinra:1:1")
          assert_body("shinra:11:11")
          assert_body("shinra:12:12")
          assert_equal(75, body.scan("shinra:").size)
        end
      end

      context "when we visit second page" do
        before { get "consumers/overview?page=2" }

        it do
          assert_ok
          assert_body(pagination)
          assert_body("shinra:32:32")
          assert_body("shinra:34:34")
          assert_body("shinra:35:35")
          assert_body("shinra:35:35")
          assert_equal(75, body.scan("shinra:").size)
        end
      end

      context "when we go beyond available pages" do
        before { get "consumers/overview?page=100" }

        it do
          assert_ok
          assert_body(pagination)
          assert_body(no_meaningful_results)
          assert_equal(0, body.scan("shinra:").size)
        end
      end
    end
  end

  describe "#performance" do
    context "when the state data is missing" do
      before do
        topics_config.consumers.states.name = states_topic

        get "consumers/performance"
      end

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end

    context "when there are no active consumers" do
      before do
        topics_config.consumers.reports.name = states_topic

        get "consumers/performance"
      end

      it do
        assert_ok
        assert_title("Consumers Performance")
        refute_body(pagination)
        assert_body(breadcrumbs)
        assert_body(no_processes)
      end
    end

    context "when commanding is enabled" do
      before do
        Karafka::Web.config.commanding.active = true

        get "consumers/performance"
      end

      it do
        assert_ok
        assert_body("Controls")
        assert_body("Commands")
      end
    end

    context "when there are active consumers" do
      before { get "consumers/performance" }

      it do
        assert_ok
        refute_body(no_processes)
        refute_body(pagination)
        assert_body(breadcrumbs)
        assert_body("shinra:1:1")
        assert_body("/consumers/shinra:1:1/subscriptions")
        assert_body("RSS")
        assert_body("ID")
        assert_body("Utilization")
        assert_body("Threads")
        assert_body("120 MB")
        assert_body("5.6%")
      end

      context "when sorting" do
        before { get "consumers/performance?sort=id+desc" }

        it { assert_ok }
      end
    end

    context "when there are active consumers reported in a transactional fashion" do
      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.reports.name = reports_topic

        produce(states_topic, Fixtures.consumers_states_file, type: :transactional)
        produce(reports_topic, Fixtures.consumers_reports_file, type: :transactional)

        get "consumers/performance"
      end

      it do
        assert_ok
        refute_body(no_processes)
        refute_body(pagination)
        assert_body(breadcrumbs)
        assert_body("shinra:1:1")
        assert_body("/consumers/shinra:1:1/subscriptions")
        assert_body("RSS")
        assert_body("ID")
        assert_body("Utilization")
        assert_body("Threads")
        assert_body("120 MB")
        assert_body("5.6%")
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
        before { get "consumers/performance" }

        it do
          assert_ok
          assert_body(pagination)
          assert_body("shinra:0:0")
          assert_body("shinra:1:1")
          assert_body("shinra:11:11")
          assert_body("shinra:12:12")
          assert_equal(75, body.scan("shinra:").size)
        end
      end

      context "when we visit second page" do
        before { get "consumers/performance?page=2" }

        it do
          assert_ok
          assert_body(pagination)
          assert_body("shinra:32:32")
          assert_body("shinra:34:34")
          assert_body("shinra:35:35")
          assert_body("shinra:35:35")
          assert_equal(75, body.scan("shinra:").size)
        end
      end

      context "when we go beyond available pages" do
        before { get "consumers/performance?page=100" }

        it do
          assert_ok
          assert_body(pagination)
          assert_body(no_meaningful_results)
          assert_equal(0, body.scan("shinra:").size)
        end
      end
    end
  end

  describe "#controls" do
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
          assert_equal(150, body.scan("shinra:").size)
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
          assert_equal(150, body.scan("shinra:").size)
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
  end

  describe "#details" do
    context "when details exist" do
      before { get "consumers/shinra:1:1/details" }

      it do
        assert_ok
        assert_body('<code class="json p-0 m-0"')
        refute_body(pagination)
      end
    end

    context "when commanding is enabled" do
      before do
        Karafka::Web.config.commanding.active = true

        get "consumers/shinra:1:1/details"
      end

      it do
        assert_ok
        assert_body("Trace")
        assert_body("Quiet")
        assert_body("Stop")
      end
    end

    context "when commanding is disabled" do
      before do
        Karafka::Web.config.commanding.active = false

        get "consumers/shinra:1:1/details"
      end

      after { Karafka::Web.config.commanding.active = true }

      it do
        assert_ok
        assert_body("btn-lockable btn-disabled")
        assert_body('title="Commanding is disabled in the Web UI configuration"')
        refute_body('title="Trace"')
        assert_body("Trace")
        assert_body("Quiet")
        assert_body("Stop")
      end
    end

    context "when trying to visit details of a process with incompatible schema" do
      before do
        topics_config.consumers.reports.name = reports_topic

        report = Fixtures.consumers_reports_json
        report[:schema_version] = "100.0"
        produce(reports_topic, report.to_json)

        get "consumers/shinra:1:1/details"
      end

      it do
        assert_equal(404, response.status)
      end
    end

    context "when details exist written in a transactional fashion" do
      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.reports.name = reports_topic

        produce(states_topic, Fixtures.consumers_states_file, type: :transactional)
        produce(reports_topic, Fixtures.consumers_reports_file, type: :transactional)

        get "consumers/shinra:1:1/details"
      end

      it do
        assert_ok
        assert_body('<code class="json p-0 m-0"')
        refute_body(pagination)
      end
    end

    context "when given process does not exist" do
      before { get "consumers/4e8f7174ae53/details" }

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end
  end

  describe "jobs/ path redirect" do
    context "when visiting the jobs/ path without type indicator" do
      before { get "consumers/shinra:1:1/jobs" }

      it "expect to redirect to running jobs page" do
        assert_equal(302, response.status)
        assert_includes(response.headers["location"], "consumers/shinra:1:1/jobs/running")
      end
    end
  end

  describe "#subscriptions" do
    context "when the subscriptions table renders" do
      before { get "consumers/shinra:1:1/subscriptions" }

      it "expect the LSO column to render without a sort link" do
        assert_ok
        assert_body("<th>LSO</th>")
        refute_body("sort=lso_risk_state")
      end

      it "expect each partition to link to the Explorer" do
        assert_body('title="Show in the Explorer"')
        assert_body("explorer/topics/default/0\"")
      end

      it "expect the other sortable columns to keep their sort links" do
        assert_body("sort=id+desc")
        assert_body("sort=lag_hybrid+desc")
        assert_body("sort=lag_hybrid_d+desc")
        assert_body("sort=committed_offset+desc")
        assert_body("sort=stored_offset+desc")
        assert_body("sort=fetch_state+desc")
        assert_body("sort=poll_state+desc")
      end
    end

    context "when subscriptions have partitions in different LSO states" do
      # Partition ids in the first column of each rendered row, in render order
      let(:partition_order) { body.scan(%r{<tr class="[^"]*">\s*<td>\s*(\d+)\s*</td>}).flatten }

      before do
        topics_config.consumers.reports.name = reports_topic

        report = Fixtures.consumers_reports_json(symbolize_names: true)
        consumer_group = report[:consumer_groups][:example_app6_app]
        report[:consumer_groups] = { example_app6_app: consumer_group }
        subscription_group = consumer_group[:subscription_groups][:c4ca4238a0b9_0]
        consumer_group[:subscription_groups] = { c4ca4238a0b9_0: subscription_group }
        subscription_group[:topics] = { default: subscription_group[:topics][:default] }

        partitions = subscription_group[:topics][:default][:partitions]
        base = partitions[:"0"]
        # One partition per state, in an input order (0, 1, 2) that is neither the severity order
        # of the states nor its reverse, so a working sort is distinguishable from no sorting
        # at all: 0 stopped, 1 active, 2 at_risk.
        partitions[:"0"] = base.merge(
          id: 0, ls_offset: 100, hi_offset: 200, ls_offset_fd: 400_000, committed_offset: 100
        )
        partitions[:"1"] = base.merge(
          id: 1, ls_offset: 200, hi_offset: 200, ls_offset_fd: 400_000, committed_offset: 100
        )
        partitions[:"2"] = base.merge(
          id: 2, ls_offset: 100, hi_offset: 200, ls_offset_fd: 400_000, committed_offset: 50
        )

        produce(reports_topic, report.to_json)
      end

      context "when requested without sorting" do
        before { get "consumers/shinra:1:1/subscriptions" }

        it "expect partitions to render in the report order" do
          assert_ok
          assert_equal(%w[0 1 2], partition_order)
        end
      end

      context "when an old URL asks to sort ascending by the LSO state" do
        before { get "consumers/shinra:1:1/subscriptions?sort=lso_risk_state+asc" }

        it "expect 200 and the report order, because this column is not sortable" do
          assert_ok
          assert_equal(%w[0 1 2], partition_order)
        end
      end

      context "when an old URL asks to sort descending by the LSO state" do
        before { get "consumers/shinra:1:1/subscriptions?sort=lso_risk_state+desc" }

        it "expect 200 and the report order, because this column is not sortable" do
          assert_ok
          assert_equal(%w[0 1 2], partition_order)
        end
      end
    end

    context "when subscriptions exist" do
      before { get "consumers/shinra:1:1/subscriptions" }

      it do
        assert_ok
        assert_body("Rebalance count")
        assert_body("This process does not consume any")
        refute_body(pagination)
      end

      it "expect to render subscription group times as time elements in badges" do
        assert_body('<span class="badge  badge-secondary badge-sm">')
        assert_body('<time class="ltr"')
        refute_body("&lt;time")
      end
    end

    context "when filtering by a matching topic name" do
      before { get_filtered("consumers/shinra:1:1/subscriptions", "default") }

      it do
        assert_ok
        assert_body("default")
        # The matching subscription group renders; subscription groups without a matching topic
        # (including the empty one) are hidden
        assert_body("Rebalance count")
        refute_body("This process does not consume any")
        assert_body('name="filter[value]"')
      end
    end

    context "when filtering by a matching consumer group name" do
      before { get_filtered("consumers/shinra:1:1/subscriptions", "example_app6_app") }

      it do
        assert_ok
        # Matching the consumer group name keeps all of its subscription groups/topics
        assert_body("Rebalance count")
      end
    end

    context "when filtering by a non-matching keyword" do
      before { get_filtered("consumers/shinra:1:1/subscriptions", "zzz-nope-zzz") }

      it do
        assert_ok
        assert_body("No results match your filter")
        refute_body("Rebalance count")
        assert_body('name="filter[value]"')
      end
    end

    context "when subscription has an unknown rebalance reason" do
      before do
        topics_config.consumers.reports.name = reports_topic

        report = Fixtures.consumers_reports_json(symbolize_names: true)

        sg = report[:consumer_groups][:example_app6_app][:subscription_groups][:c4ca4238a0b9_0]
        sg[:state][:rebalance_reason] = ""

        produce(reports_topic, report.to_json)

        get "consumers/shinra:1:1/subscriptions"
      end

      it do
        assert_ok
        assert_body("Rebalance count")
        assert_body("Unknown")
        assert_body("This process does not consume any")
        refute_body(pagination)
      end
    end

    context "when subscriptions exist and was reported in a transactional fashion" do
      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.reports.name = reports_topic

        produce(states_topic, Fixtures.consumers_states_file, type: :transactional)
        produce(reports_topic, Fixtures.consumers_reports_file, type: :transactional)

        get "consumers/shinra:1:1/subscriptions"
      end

      it do
        assert_ok
        assert_body("Rebalance count")
        assert_body("This process does not consume any")
        refute_body(pagination)
      end
    end

    context "when trying to visit subscriptions of a process with incompatible schema" do
      before do
        topics_config.consumers.reports.name = reports_topic

        report = Fixtures.consumers_reports_json
        report[:schema_version] = "100.0"
        produce(reports_topic, report.to_json)

        get "consumers/shinra:1:1/subscriptions"
      end

      it do
        assert_equal(404, response.status)
      end
    end

    context "when given process has no subscriptions at all" do
      before do
        topics_config.consumers.reports.name = reports_topic

        report = Fixtures.consumers_reports_json(symbolize_names: false)
        report["consumer_groups"] = {}

        produce(reports_topic, report.to_json)

        get "consumers/shinra:1:1/subscriptions"
      end

      it do
        assert_ok
        assert_body("This process is not subscribed to any topics")
        refute_body(pagination)
      end
    end

    context "when given process does not exist" do
      before do
        topics_config.consumers.reports.name = reports_topic

        get "consumers/4e8f7174ae53/subscriptions"
      end

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end

    context "when checking which partitions are marked" do
      let(:report) { Fixtures.consumers_reports_json(symbolize_names: false) }
      let(:partitions) do
        report["consumer_groups"]
          .values
          .flat_map { |cg| cg["subscription_groups"].values }
          .flat_map { |sg| sg["topics"].values }
          .flat_map { |topic| topic["partitions"].values }
      end

      before do
        topics_config.consumers.reports.name = reports_topic
        partitions.each { |details| details.merge!("poll_state" => "active", "lag_stored" => 1) }
      end

      it "expect to mark a paused one" do
        partitions.first["poll_state"] = "paused"
        produce(reports_topic, report.to_json)

        get "consumers/shinra:1:1/subscriptions"

        assert_ok
        assert_body("status-row-warning")
      end

      it "expect not to mark any when all is good" do
        produce(reports_topic, report.to_json)

        get "consumers/shinra:1:1/subscriptions"

        assert_ok
        refute_body("status-row-warning")
        refute_body("status-row-error")
      end
    end

    context "when subscription group has a static membership instance_id" do
      before do
        topics_config.consumers.reports.name = reports_topic

        report = Fixtures.consumers_reports_json(symbolize_names: false)

        # Set instance_id on the subscription group
        sg = report["consumer_groups"]["example_app6_app"]["subscription_groups"]["c4ca4238a0b9_0"]
        sg["instance_id"] = "my-static-member-456"

        produce(reports_topic, report.to_json)

        get "consumers/shinra:1:1/subscriptions"
      end

      it do
        assert_ok
        assert_body("my-static-member-456")
        assert_body("Static Membership ID")
        assert_body('title="Static Membership ID (group.instance.id)"')
        assert_body("Consumer Group")
        assert_body("Subscription Group")
      end
    end

    context "when subscription groups report their member ids" do
      before do
        topics_config.consumers.reports.name = reports_topic

        produce(reports_topic, Fixtures.consumers_reports_file)

        get "consumers/shinra:1:1/subscriptions"
      end

      it "expect them to be on the memberships tab, not here" do
        assert_ok
        assert_body("consumers/shinra:1:1/memberships")
        refute_body("karafka-1c5e2b3a-7d4f-4e8a-b6c9-0f2a3d4e5b6c")
      end
    end

    context "when subscription group does not have static membership" do
      before do
        topics_config.consumers.reports.name = reports_topic

        report = Fixtures.consumers_reports_json(symbolize_names: false)

        # Ensure instance_id is false (no static membership) on all subscription groups
        # across all consumer groups
        report["consumer_groups"].each_value do |cg|
          cg["subscription_groups"].each_value do |sg|
            sg["instance_id"] = false
          end
        end

        produce(reports_topic, report.to_json)

        get "consumers/shinra:1:1/subscriptions"
      end

      it do
        assert_ok
        refute_body("Static Membership ID")
        # Tooltips for consumer group and subscription group should still be present
        assert_body("Consumer Group")
        assert_body("Subscription Group")
      end
    end

    context "when commanding is enabled" do
      before do
        Karafka::Web.config.commanding.active = true

        get "consumers/shinra:1:1/subscriptions"
      end

      it "expect to show partition edit options without disabled state" do
        assert_ok
        refute_body("btn-info btn-sm btn-disabled")
        refute_body("btn-warning btn-sm btn-disabled")
        refute_body("Commanding is disabled in the Web UI configuration")
        assert_body('title="Edit the offset position for this topic partition"')
      end
    end

    context "when commanding is disabled" do
      before do
        Karafka::Web.config.commanding.active = false

        get "consumers/shinra:1:1/subscriptions"
      end

      after { Karafka::Web.config.commanding.active = true }

      it "expect to show partition edit options in disabled state" do
        assert_ok
        assert_body("btn-info btn-sm btn-disabled")
        assert_body("btn-warning btn-sm btn-disabled")
        assert_body('title="Commanding is disabled in the Web UI configuration"')
        refute_body('title="Edit the offset position for this topic partition"')
      end
    end
  end

  # both when it matches and when it does not.
  describe "filtering" do
    {
      "id" => { matching: "shinra", non_matching: "no-such-process" },
      "subscribed_topics" => { matching: "visits", non_matching: "no-such-topic" },
      "tags" => { matching: "8cbff36", non_matching: "no-such-tag" }
    }.each do |field, values|
      context "when filtering by the #{field} field" do
        context "when the value matches" do
          before { get_filtered("consumers/overview", field, values.fetch(:matching)) }

          it "keeps the matching process" do
            assert_ok
            assert_body("shinra:1:1")
            # The selected field stays selected in the field dropdown
            assert_body(%(value="#{field}" selected))
          end
        end

        context "when the value does not match" do
          before do
            get_filtered("consumers/overview", field, values.fetch(:non_matching))
          end

          it "filters the process out" do
            assert_ok
            refute_body("shinra:1:1")
            # The filtering box stays rendered (so the filter can be adjusted or reset) and we do
            # not fall back to the "no consumers at all" empty state, they are just filtered out
            assert_body('name="filter[value]"')
            refute_body(no_processes)
          end
        end
      end
    end

    context "when scoping to a field the value does not belong to" do
      # 'visits' is a subscribed topic, not part of the process id 'shinra:1:1', so scoping to the
      # id field must exclude it (proving the field scoping actually applies)
      before { get_filtered("consumers/overview", id: "visits") }

      it do
        assert_ok
        refute_body("shinra:1:1")
      end
    end

    context "when filtering with a plain keyword (no field selected)" do
      context "when it matches on any attribute" do
        before { get_filtered("consumers/overview", "8cbff36") }

        it do
          assert_ok
          assert_body("shinra:1:1")
        end
      end

      context "when it does not match anything" do
        before { get_filtered("consumers/overview", "nothing-matches-this-keyword") }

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
        get_filtered("consumers/overview", id: "web-a")

        assert_ok
        assert_body("web-a:1:1")
        refute_body("web-b:2:2")
      end
    end

    context "when the filtered results span multiple pages" do
      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.reports.name = reports_topic

        states = Fixtures.consumers_states_json(symbolize_names: false)
        states["processes"] = {}
        base_report = Fixtures.consumers_reports_json(symbolize_names: false)

        # 60 processes that all match the "match-me" filter, so the filtered result set spans
        # more than one page (25 per page)
        60.times do |i|
          id = "match-me:#{i}:#{i}"
          states["processes"][id] = { "dispatched_at" => 2_690_818_669.526_218, "offset" => i }

          report = base_report.dup
          report["process"] = base_report["process"].merge("id" => id)

          produce(reports_topic, report.to_json, key: id)
        end

        produce(states_topic, states.to_json)
      end

      context "when on the first filtered page" do
        before { get_filtered("consumers/overview", id: "match-me") }

        it "paginates the filtered set and keeps the filter active" do
          assert_ok
          assert_body(pagination)
          assert_equal(75, body.scan("match-me:").size)
          assert_body('value="match-me"')
        end
      end

      context "when on the second filtered page" do
        before { get_filtered("consumers/overview", id: "match-me", page: 2) }

        it "shows the next filtered page with the filter still applied" do
          assert_ok
          assert_body(pagination)
          assert_equal(75, body.scan("match-me:").size)
          # The filter is preserved across pagination
          assert_body('value="match-me"')
          assert_body('value="id" selected')
        end
      end

      context "when filtering, sorting and paginating all at once" do
        context "when on the first page" do
          before do
            get_filtered("consumers/overview", id: "match-me", sort: "id desc", page: 1)
          end

          it "applies the filter, the sort and the page together" do
            assert_ok
            assert_body(pagination)
            # filtered to the match-me set...
            assert_equal(75, body.scan("match-me:").size)
            assert_body('value="match-me"')
            # ...and actually sorted descending by id, so the lexicographically-largest id leads
            assert_operator(body.index("match-me:9:9"), :<, body.index("match-me:8:8"))
          end
        end

        context "when on the second page" do
          before do
            get_filtered("consumers/overview", id: "match-me", sort: "id desc", page: 2)
          end

          it "carries the filter and sort onto the next page" do
            assert_ok
            assert_body(pagination)
            assert_equal(75, body.scan("match-me:").size)
            assert_body('value="match-me"')
            # the first page's leading (sorted) row is not repeated on page 2
            refute_body("match-me:9:9")
          end
        end
      end
    end
  end

  describe "#memberships" do
    let(:report) { Fixtures.consumers_reports_json(symbolize_names: false) }
    let(:subscription_groups) do
      report["consumer_groups"].values.flat_map { |cg| cg["subscription_groups"].values }
    end

    before { topics_config.consumers.reports.name = reports_topic }

    context "when the process does not exist" do
      before { get "consumers/4e8f7174ae53/memberships" }

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end

    context "when subscription groups report their member ids" do
      before do
        produce(reports_topic, report.to_json)

        get "consumers/shinra:1:1/memberships"
      end

      it "expect to list each subscription group with its member id linked to the group members" do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("Memberships (2)")
        assert_body("karafka-1c5e2b3a-7d4f-4e8a-b6c9-0f2a3d4e5b6c")
        assert_body(
          "/consumer_groups/example_app6_app/members" \
          "?filter[field]=member_id&amp;filter[value]=karafka-1c5e2b3a-7d4f-4e8a-b6c9-0f2a3d4e5b6c"
        )
        assert_body("my-static-instance-8b1f6c2e-3f2d-4a8e-9c1b-2d7e5f4a9b10")
        assert_body("my-static-instance")
        assert_body(%(href="/consumers/shinra:1:1/subscriptions#c4ca4238a0b9_0"))
        refute_body("Not known yet")
      end
    end

    context "when there are many subscription groups" do
      let(:memberships_path) { "consumers/shinra:1:1/memberships" }

      before do
        first, second = subscription_groups
        first.merge!("id" => "sg_first", "member_id" => "member-b", "instance_id" => "static-one")
        second.merge!("id" => "sg_second", "member_id" => "member-a", "instance_id" => false)
        produce(reports_topic, report.to_json)
      end

      it "expect to filter them by any of the fields" do
        [
          ["subscription_group", "FIRST", "member-b"],
          ["subscription_group", "second", "member-a"],
          ["member_id", "member-a", "member-a"],
          ["instance_id", "static-one", "member-b"]
        ].each do |field, value, visible|
          hidden = (%w[member-a member-b] - [visible]).first

          get "#{memberships_path}?filter[field]=#{field}&filter[value]=#{value}"

          assert_ok
          assert_body(">Static membership ID<")
          # The keyword itself is also in the search box, hence links
          assert_body("filter[value]=#{visible}\"")
          refute_body("filter[value]=#{hidden}\"")
          assert_body("Memberships (2)")
        end
      end

      it "expect to filter them by the consumer group" do
        get "#{memberships_path}?filter[field]=consumer_group&filter[value]=example_app6"

        assert_ok
        refute_body("No results match your filter")
      end

      it "expect to say when nothing matches and keep the search box" do
        get "#{memberships_path}?filter[field]=member_id&filter[value]=nothing"

        assert_ok
        assert_body("No results match your filter")
        assert_body("filter[value]")
        refute_body("Static Membership ID")
      end

      it "expect to mark only those that are not up and steady" do
        subscription_groups.each { |sg| sg["state"].merge!("state" => "up", "join_state" => "steady") }
        produce(reports_topic, report.to_json)
        get memberships_path

        assert_ok
        refute_body("status-row-warning")

        subscription_groups.first["state"]["join_state"] = "wait-join"
        produce(reports_topic, report.to_json)
        get memberships_path

        assert_ok
        assert_equal(1, body.scan("status-row-warning").size)
      end

      it "expect to sort them" do
        { "asc" => :<, "desc" => :> }.each do |order, operator|
          get "#{memberships_path}?sort=member_id+#{order}"

          assert_ok
          assert_operator(body.index("member-a"), operator, body.index("member-b"))
        end
      end
    end

    context "when a member id holds HTML" do
      before do
        subscription_groups.first["member_id"] = "karafka-<b>member</b>-123"
        produce(reports_topic, report.to_json)

        get "consumers/shinra:1:1/memberships"
      end

      it "expect it escaped in the text and in the link" do
        assert_ok
        assert_body("karafka-&lt;b&gt;member&lt;/b&gt;-123")
        assert_body("filter[value]=karafka-%3Cb%3Emember%3C%2Fb%3E-123")
        refute_body("<b>member</b>")
      end
    end

    context "when subscription groups do not know their member ids" do
      before do
        subscription_groups.each { |sg| sg["member_id"] = "" }
        produce(reports_topic, report.to_json)

        get "consumers/shinra:1:1/memberships"
      end

      it do
        assert_ok
        assert_body("Not known yet")
        refute_body("filter[field]=member_id")
      end
    end

    context "when the report comes from a process that does not report member ids" do
      before do
        subscription_groups.each { |sg| sg.delete("member_id") }
        produce(reports_topic, report.to_json)

        get "consumers/shinra:1:1/memberships"
      end

      it do
        assert_ok
        assert_body("Not known yet")
      end
    end

    context "when the process is not subscribed to anything" do
      before do
        report["consumer_groups"] = {}
        produce(reports_topic, report.to_json)

        get "consumers/shinra:1:1/memberships"
      end

      it do
        assert_ok
        assert_body("Memberships (0)")
        refute_body("Static Membership ID")
        refute_body("filter[value]")
      end
    end
  end
end
