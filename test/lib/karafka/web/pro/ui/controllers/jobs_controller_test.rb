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

  let(:states_topic) { create_topic }
  let(:reports_topic) { create_topic }

  describe "jobs/ path redirect" do
    context "when visiting the jobs/ path without type indicator" do
      before { get "jobs" }

      it "expect to redirect to running jobs page" do
        assert_equal(302, response.status)
        assert_includes(response.headers["location"], "jobs/running")
      end
    end
  end

  describe "#running" do
    context "when needed topics are missing" do
      before do
        topics_config.consumers.states.name = generate_topic_name
        topics_config.consumers.metrics.name = generate_topic_name
        topics_config.consumers.reports.name = generate_topic_name
        topics_config.errors.name = generate_topic_name

        get "jobs/running"
      end

      it do
        refute(response.ok?)
        assert_equal(404, response.status)
      end
    end

    context "when needed topics are present" do
      before { get "jobs/running" }

      it do
        assert_ok
        assert_body("2023-08-01T09:47:51")
        assert_body("ActiveJob::Consumer")
        assert_body(%(title="Process details"))
        assert_body(breadcrumbs)
        refute_body(pagination)
      end

      it "expect the first, last and committed offsets to link to the Explorer" do
        # Job details from the consumers_reports/current.json fixture
        assert_body('href="/explorer/topics/default/0/327359"')
        assert_body('href="/explorer/topics/default/0/327361"')
        assert_body('href="/explorer/topics/default/0/327358"')
      end
    end

    context "when sorting by a value with invalid UTF-8 bytes" do
      before { get "jobs/running?sort=name%FF" }

      it "refuses the request with the 400 page" do
        assert_equal(400, last_response.status)
        assert_body("Bad request.")
      end
    end

    context "when filtering by a key with invalid UTF-8 bytes" do
      before { get "jobs/running?key=%FF" }

      it "renders the listing because Kafka keys can be binary" do
        assert_ok
        assert_includes(response.body.b, "\xFF".b)
      end
    end

    context "when filtering running jobs by a matching keyword" do
      before { get_filtered("jobs/running", "ActiveJob") }

      it "keeps the matching jobs" do
        assert_ok
        assert_body("ActiveJob::Consumer")
        refute_body("No results match your filter")
      end
    end

    context "when filtering running jobs by a non-matching keyword" do
      before { get_filtered("jobs/running", "zzz-no-such-job") }

      it "shows the filter-specific empty state" do
        assert_ok
        assert_body("No results match your filter")
        refute_body("ActiveJob::Consumer")
      end
    end

    context "when we have only jobs different than running" do
      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.reports.name = reports_topic

        data = Fixtures.consumers_states_json(symbolize_names: false)
        report = Fixtures.consumers_reports_json(symbolize_names: false)
        report["jobs"][0]["status"] = "pending"

        produce(reports_topic, report.to_json)
        produce(states_topic, data.to_json)

        get "jobs/running"
      end

      it do
        assert_ok
        assert_body("There are no running jobs at the moment")
        refute_body("ActiveJob::Consumer")
        assert_body(breadcrumbs)
        refute_body(pagination)
      end
    end

    context "when there are more jobs than fits on a single page" do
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

      context "when visiting first page" do
        before { get "jobs/running" }

        it do
          assert_ok
          assert_body("2023-08-01T09:47:51")
          assert_equal(25, body.scan("ActiveJob::Consumer").size)
          assert_body(breadcrumbs)
          assert_body(pagination)
          assert_body("shinra:0:0")
          assert_body("shinra:1:1")
          assert_body("shinra:11:11")
          assert_body("shinra:12:12")
          assert_equal(75, body.scan("shinra:").size)
        end

        context "when sorted" do
          before { get "jobs/running?sort=consumer+desc" }

          it { assert_ok }
        end
      end

      context "when visiting page with data published in a transactional fashion" do
        before do
          topics_config.consumers.states.name = states_topic
          topics_config.consumers.reports.name = reports_topic

          produce(states_topic, Fixtures.consumers_states_file, type: :transactional)
          produce(reports_topic, Fixtures.consumers_reports_file, type: :transactional)

          get "jobs/running"
        end

        it do
          assert_ok
          assert_body("2023-08-01T09:47:51")
          assert_equal(25, body.scan("ActiveJob::Consumer").size)
          assert_body(breadcrumbs)
          assert_body(pagination)
          assert_body("shinra:0:0")
          assert_body("shinra:1:1")
          assert_body("shinra:11:11")
          assert_body("shinra:12:12")
          assert_equal(75, body.scan("shinra:").size)
        end
      end

      context "when visiting higher page" do
        before { get "jobs/running?page=2" }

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

      context "when visiting page beyond available" do
        before { get "jobs/running?page=100" }

        it do
          assert_ok
          assert_body(pagination)
          assert_equal(0, body.scan("shinra:").size)
          assert_body(no_meaningful_results)
        end
      end
    end

    context "when we visit tick jobs" do
      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.reports.name = reports_topic

        data = Fixtures.consumers_states_json(symbolize_names: false)
        report = Fixtures.consumers_reports_json(symbolize_names: false)
        report["jobs"][0]["type"] = "tick"

        produce(reports_topic, report.to_json)
        produce(states_topic, data.to_json)

        get "jobs/running"
      end

      it do
        assert_ok
        assert_body("2023-08-01T09:47:51")
        assert_body("ActiveJob::Consumer")
        assert_body(breadcrumbs)
        assert_body("#tick")
        refute_body("#consume")
        refute_body(pagination)
      end
    end

    context "when we visit shutdown jobs" do
      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.reports.name = reports_topic

        data = Fixtures.consumers_states_json(symbolize_names: false)
        report = Fixtures.consumers_reports_json(symbolize_names: false)
        report["jobs"][0]["type"] = "shutdown"

        produce(reports_topic, report.to_json)
        produce(states_topic, data.to_json)

        get "jobs/running"
      end

      it do
        assert_ok
        assert_body("2023-08-01T09:47:51")
        assert_body("ActiveJob::Consumer")
        assert_body(breadcrumbs)
        assert_body("#shutdown")
        refute_body("#consume")
        refute_body(pagination)
      end
    end
  end

  describe "#pending" do
    context "when needed topics are missing" do
      before do
        topics_config.consumers.states.name = generate_topic_name
        topics_config.consumers.metrics.name = generate_topic_name
        topics_config.consumers.reports.name = generate_topic_name
        topics_config.errors.name = generate_topic_name

        get "jobs/pending"
      end

      it do
        refute(response.ok?)
        assert_equal(404, response.status)
      end
    end

    context "when needed topics are present with data" do
      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.reports.name = reports_topic

        data = Fixtures.consumers_states_json(symbolize_names: false)
        report = Fixtures.consumers_reports_json(symbolize_names: false)
        report["jobs"][0]["status"] = "pending"

        produce(reports_topic, report.to_json)
        produce(states_topic, data.to_json)

        get "jobs/pending"
      end

      it do
        assert_ok
        assert_body("2023-08-01T09:47:51")
        assert_body("ActiveJob::Consumer")
        assert_body(breadcrumbs)
        refute_body(pagination)
      end
    end

    context "when we have only jobs different than pending" do
      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.reports.name = reports_topic

        data = Fixtures.consumers_states_json(symbolize_names: false)
        report = Fixtures.consumers_reports_json(symbolize_names: false)
        report["jobs"][0]["status"] = "running"

        produce(reports_topic, report.to_json)
        produce(states_topic, data.to_json)

        get "jobs/pending"
      end

      it do
        assert_ok
        assert_body("There are no pending jobs at the moment")
        refute_body("ActiveJob::Consumer")
        assert_body(breadcrumbs)
        refute_body(pagination)
      end
    end

    context "when there are more jobs than fits on a single page" do
      before do
        topics_config.consumers.states.name = states_topic
        topics_config.consumers.reports.name = reports_topic

        data = Fixtures.consumers_states_json(symbolize_names: false)
        base_report = Fixtures.consumers_reports_json(symbolize_names: false)

        base_report["jobs"].first["status"] = "pending"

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

      context "when visiting first page" do
        before { get "jobs/pending" }

        it do
          assert_ok
          assert_body("2023-08-01T09:47:51")
          assert_equal(25, body.scan("ActiveJob::Consumer").size)
          assert_body(breadcrumbs)
          assert_body(pagination)
          assert_body("shinra:0:0")
          assert_body("shinra:1:1")
          assert_body("shinra:11:11")
          assert_body("shinra:12:12")
          assert_equal(75, body.scan("shinra:").size)
        end
      end

      context "when visiting page with data published in a transactional fashion" do
        before do
          topics_config.consumers.states.name = states_topic
          topics_config.consumers.reports.name = reports_topic

          produce(states_topic, Fixtures.consumers_states_file, type: :transactional)
          produce(reports_topic, Fixtures.consumers_reports_file, type: :transactional)

          get "jobs/pending"
        end

        it do
          assert_ok
          assert_body("2023-08-01T09:47:51")
          assert_equal(25, body.scan("ActiveJob::Consumer").size)
          assert_body(breadcrumbs)
          assert_body(pagination)
          assert_body("shinra:0:0")
          assert_body("shinra:1:1")
          assert_body("shinra:11:11")
          assert_body("shinra:12:12")
          assert_equal(75, body.scan("shinra:").size)
        end
      end

      context "when visiting higher page" do
        before { get "jobs/pending?page=2" }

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

      context "when visiting page beyond available" do
        before { get "jobs/pending?page=100" }

        it do
          assert_ok
          assert_body(pagination)
          assert_equal(0, body.scan("shinra:").size)
          assert_body(no_meaningful_results)
        end
      end
    end
  end
end
