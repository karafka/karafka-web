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

  let(:errors_topic) { create_topic(partitions: partitions) }
  let(:partitions) { 2 }
  let(:error_report) { Fixtures.errors_file }
  let(:no_errors) { "There are no errors in this errors topic partition" }
  let(:search_button) { 'title="Search in this topic"' }

  before { topics_config.errors.name = errors_topic }

  describe "#index" do
    context "when needed topics are missing" do
      let(:errors_topic) { generate_topic_name }

      before { get "errors" }

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end

    context "when there are no errors" do
      before { get "errors" }

      it do
        assert_ok
        assert_body("This topic is empty and does not contain any data")
        assert_body(breadcrumbs)
        refute_body(pagination)
        refute_body(search_button)
        assert_body(disabled_action("This topic is empty and does not contain any data"))
      end
    end

    context "when there are only few errors in one partition" do
      before do
        produce_many(errors_topic, Array.new(3) { error_report }, partition: 0)

        get "errors"
      end

      it do
        assert_ok
        refute_body(no_errors)
        assert_body("shinra:1555833:4e8f7174ae53")
        assert_equal(3, body.scan("StandardError:").size)
        refute_body(pagination)
        assert_body(breadcrumbs)
        assert_body(search_button)
      end
    end

    context "when an error has a topic, a partition and a last offset" do
      before do
        produce(errors_topic, error_report, partition: 0)

        get "errors"
      end

      it "expect the origin badge to link to the last offset message in the Explorer" do
        assert_ok
        assert_body('<a href="/explorer/topics/default/0/3788359">')
        assert_body("default-[0]")
      end
    end

    context "when an error has a topic and a partition but no last offset" do
      let(:error_report) do
        Fixtures.errors_json.merge(
          type: "librdkafka.dispatch_error",
          details: { topic: "default", partition: 2, offset: 100 }
        ).to_json
      end

      before do
        produce(errors_topic, error_report, partition: 0)

        get "errors"
      end

      it "expect the origin badge to link to the partition in the Explorer" do
        assert_ok
        assert_body('<a href="/explorer/topics/default/2">')
        assert_body("default-[2]")
      end
    end

    context "when an error has a topic, a partition and an empty batch last offset" do
      let(:error_report) do
        Fixtures.errors_json.merge(
          type: "consumer.tick.error",
          details: { topic: "default", partition: 0, first_offset: -1001, last_offset: -1001 }
        ).to_json
      end

      before do
        produce(errors_topic, error_report, partition: 0)

        get "errors"
      end

      it "expect the origin badge to link to the partition in the Explorer" do
        assert_ok
        assert_body('<a href="/explorer/topics/default/0">')
      end
    end

    context "when a producer error was never assigned a partition" do
      let(:error_report) do
        Fixtures.errors_json.merge(
          type: "librdkafka.dispatch_error",
          details: { topic: "default", partition: -1, offset: -1001 }
        ).to_json
      end

      before do
        produce(errors_topic, error_report, partition: 0)

        get "errors"
      end

      it "expect the origin badge to link to the topic in the Explorer" do
        assert_ok
        assert_body('<a href="/explorer/topics/default">')
        refute_body("explorer/topics/default/-1")
      end
    end

    context "when an error has a topic but no partition" do
      let(:error_report) do
        Fixtures.errors_json.merge(details: { topic: "default", last_offset: 10 }).to_json
      end

      before do
        produce(errors_topic, error_report, partition: 0)

        get "errors"
      end

      it "expect the origin badge to link to the topic in the Explorer" do
        assert_ok
        assert_body('<a href="/explorer/topics/default">')
      end
    end

    context "when an error has no topic" do
      let(:error_report) do
        Fixtures.errors_json.merge(type: "web.ui.error", details: {}).to_json
      end

      before do
        produce(errors_topic, error_report, partition: 0)

        get "errors"
      end

      it "expect the origin badge to stay plain" do
        assert_ok
        assert_match(%r{<td>\s*<span class="badge badge-secondary">\s*web\.ui\.error}, body)
        refute_match(%r{<a [^>]*>\s*<span class="badge badge-secondary">\s*web\.ui\.error}, body)
      end
    end

    context "when an error message has 200 characters" do
      let(:error_message) { "<b>#{"x" * 193}</b>" }
      let(:error_report) { Fixtures.errors_json.merge(error_message: error_message).to_json }

      before do
        produce(errors_topic, error_report, partition: 0)

        get "errors"
      end

      it "expect to show the full escaped message with no ellipsis" do
        assert_ok
        assert_body("&lt;b&gt;#{"x" * 193}&lt;/b&gt;")
        refute_body("<b>#{"x" * 193}</b>")
        refute_body("…")
        refute_body('<span title="&lt;b&gt;')
      end
    end

    context "when an error message is longer than 200 characters" do
      let(:error_message) { "#{"x" * 200}<b>tail</b>" }
      let(:error_report) { Fixtures.errors_json.merge(error_message: error_message).to_json }

      before do
        produce(errors_topic, error_report, partition: 0)

        get "errors"
      end

      it "expect to cut it with an ellipsis and show the full escaped message in the title" do
        assert_ok
        assert_body(%(<span title="#{"x" * 200}&lt;b&gt;tail&lt;/b&gt;">#{"x" * 199}…</span>))
        refute_body("<b>tail</b>")
      end
    end

    context "when an error has html in its type and process id" do
      let(:error_report) do
        Fixtures.errors_json.merge(
          type: "<script>alert(1)</script>",
          details: {},
          process: { id: "<b>process</b>" }
        ).to_json
      end

      before do
        produce(errors_topic, error_report, partition: 0)

        get "errors"
      end

      it "expect to render them escaped" do
        assert_ok
        assert_body("&lt;script&gt;alert(1)&lt;/script&gt;")
        assert_body("&lt;b&gt;process&lt;/b&gt;")
        refute_body("<script>alert(1)</script>")
        refute_body("<b>process</b>")
      end
    end

    context "when a partition contains a foreign message published by a user" do
      before do
        produce_many(errors_topic, Array.new(2) { error_report }, partition: 0)
        produce(errors_topic, { a: "1" }.to_json, partition: 0)

        get "errors"
      end

      it "renders the valid errors and a placeholder with an explorer link instead of 500-ing" do
        assert_ok
        assert_body("shinra:1555833:4e8f7174ae53")
        assert_body("not a valid Karafka error report")
        # The placeholder keeps a Details link that opens the raw message in the Explorer
        assert_body("explorer/topics/#{errors_topic}/0/2")
      end
    end

    context "when there are only few errors in many partitions" do
      before do
        partitions.times do |i|
          produce_many(errors_topic, Array.new(3) { error_report }, partition: i)
        end

        get "errors"
      end

      it do
        assert_ok
        refute_body(no_errors)
        assert_body("shinra:1555833:4e8f7174ae53")
        assert_equal(6, body.scan("StandardError:").size)
        refute_body(pagination)
        assert_body(breadcrumbs)
      end
    end

    context "when there are enough errors for pagination to kick in" do
      before do
        partitions.times do |i|
          produce_many(errors_topic, Array.new(30) { error_report }, partition: i)
        end

        get "errors"
      end

      it do
        assert_ok
        refute_body(no_errors)
        assert_body("shinra:1555833:4e8f7174ae53")
        assert_equal(25, body.scan("StandardError:").size)
        assert_body(pagination)
        assert_body(breadcrumbs)
      end
    end

    context "when we want to visit second offset page with pagination" do
      before do
        partitions.times do |i|
          produce_many(errors_topic, Array.new(30) { error_report }, partition: i)
        end

        get "errors?page=1"
      end

      it do
        assert_ok
        refute_body(no_errors)
        assert_body("shinra:1555833:4e8f7174ae53")
        assert_equal(25, body.scan("StandardError:").size)
        assert_body(pagination)
        assert_body(breadcrumbs)
      end
    end
  end

  describe "#partition" do
    context "when there are no errors" do
      before { get "errors/1" }

      it do
        assert_ok
        assert_match(%r{<h1 class="page-title[^"]*">\s*Errors in partition 1\s*</h1>}, body)
        assert_body(no_errors)
        assert_body(breadcrumbs)
        refute_body(pagination)
        refute_body(search_button)
        refute_body("offset-lookup-datepicker")
        refute_body("timestamp-form")
        assert_body(disabled_action("This partition is empty and does not contain any data"))
      end
    end

    context "when there are only few errors on a selected partition" do
      before do
        produce_many(errors_topic, Array.new(3) { error_report }, partition: 1)

        get "errors/1"
      end

      it do
        assert_ok
        refute_body(no_errors)
        assert_body("shinra:1555833:4e8f7174ae53")
        assert_equal(3, body.scan("StandardError:").size)
        refute_body(pagination)
        assert_body("high: 3")
        assert_body("low: 0")
        assert_body(breadcrumbs)
        assert_body(search_button)
        assert_body("search/?partition=1")
        assert_body("offset-lookup-datepicker")
        assert_body("timestamp-form")
      end
    end

    context "when there are enough errors for pagination to kick in" do
      before do
        produce_many(errors_topic, Array.new(30) { error_report }, partition: 1)

        get "errors/1"
      end

      it do
        assert_ok
        refute_body(no_errors)
        assert_body("shinra:1555833:4e8f7174ae53")
        assert_equal(25, body.scan("StandardError:").size)
        assert_body(pagination)
        assert_body("high: 30")
        assert_body("low: 0")
        assert_body(breadcrumbs)
      end
    end

    context "when we want to visit second offset page with pagination" do
      before do
        produce_many(errors_topic, Array.new(30) { error_report }, partition: 1)

        get "errors/1?offset=0"
      end

      it do
        assert_ok
        refute_body(no_errors)
        assert_body("shinra:1555833:4e8f7174ae53")
        assert_equal(25, body.scan("StandardError:").size)
        assert_body(pagination)
        assert_body("high: 30")
        assert_body("low: 0")
        assert_body(breadcrumbs)
      end
    end

    context "when we want to visit high offset page with pagination" do
      before do
        produce_many(errors_topic, Array.new(30) { error_report }, partition: 1)

        get "errors/1?offset=29"
      end

      it do
        assert_ok
        refute_body(no_errors)
        assert_body("shinra:1555833:4e8f7174ae53")
        assert_equal(1, body.scan("StandardError:").size)
        assert_body(pagination)
        assert_body("high: 30")
        assert_body("low: 0")
        assert_body(breadcrumbs)
      end
    end

    context "when we want to visit page beyond pagination" do
      before do
        produce_many(errors_topic, Array.new(30) { error_report }, partition: 1)

        get "errors/1?offset=129"
      end

      it do
        assert_ok
        refute_body(no_errors)
        assert_equal(25, body.scan("StandardError:").size)
        assert_body(pagination)
        assert_body("high: 30")
        assert_body("low: 0")
        assert_body(breadcrumbs)
        assert_body(search_button)
      end
    end
  end

  describe "#show" do
    context "when visiting offset that does not exist" do
      before { get "errors/0/123456" }

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end

    context "when visiting a foreign message published by a user" do
      before do
        produce(errors_topic, { a: "1" }.to_json, partition: 0)
        get "errors/0/0"
      end

      it "renders the empty-offset placeholder instead of 500-ing" do
        assert_ok
        assert_match(%r{<h1 class="page-title[^"]*">\s*Error at offset 0\s*</h1>}, body)
        assert_body("not a valid Karafka error report")
      end
    end

    context "when visiting error that does exist" do
      before do
        produce(errors_topic, error_report, partition: 0)

        get "errors/0/0"
      end

      it do
        assert_ok
        assert_body("shinra:1555833:4e8f7174ae53")
        assert_equal(3, body.scan("StandardError").size)
        assert_body(breadcrumbs)
        refute_body(pagination)
        refute_body("This feature is available only")
      end

      it "expect to render the backtrace as plain text with gem frames muted and application ones plain" do
        refute_body("wrapped json")
        assert_body('<code class="wrapped hljs nohighlight p-0 m-0">')
        assert_body("app/jobs/visitors_job.rb:9:in")
        refute_body('<span class="text-muted">app/jobs/visitors_job.rb')
        refute_body('<span class="font-bold">app/')
        assert_body('<span class="text-muted">gems/activejob-7.0.6/lib/active_job/')
      end

      it "expect the topic, partition and offsets to link to the Explorer" do
        # Details from the errors/current.json fixture
        assert_body('href="/explorer/topics/default"')
        assert_body('href="/explorer/topics/default/0"')
        assert_body('href="/explorer/topics/default/0/3788358"')
        assert_body('href="/explorer/topics/default/0/3788359"')
        assert_body('href="/explorer/topics/default/0/3788357"')
      end
    end

    context "when visiting an error with html in its type and tags" do
      let(:error_report) do
        Fixtures.errors_json.merge(
          type: "<script>alert(1)</script>",
          details: { tags: ["<b>tag</b>"] }
        ).to_json
      end

      before do
        produce(errors_topic, error_report, partition: 0)
        get "errors/0/0"
      end

      it "expect to render them escaped" do
        assert_ok
        assert_body('badge-secondary">&lt;script&gt;alert(1)&lt;/script&gt;</span>')
        assert_body('<span class="badge badge-info">&lt;b&gt;tag&lt;/b&gt;</span>')
        refute_body("<script>alert(1)</script>")
        refute_body("<b>tag</b>")
      end
    end

    context "when visiting a producer dispatch error with a singular offset" do
      let(:producer_error) do
        Fixtures.errors_json.merge(
          type: "librdkafka.dispatch_error",
          details: { topic: "default", partition: 2, offset: 100 }
        ).to_json
      end

      before do
        produce(errors_topic, producer_error, partition: 0)

        get "errors/0/0"
      end

      it "expect the topic, partition and the singular offset to link to the Explorer" do
        assert_ok
        assert_body('href="/explorer/topics/default"')
        assert_body('href="/explorer/topics/default/2"')
        assert_body('href="/explorer/topics/default/2/100"')
      end
    end

    context "when visiting an error report with a negative partition" do
      let(:error_report) do
        Fixtures.errors_json.merge(
          type: "librdkafka.dispatch_error",
          details: { topic: "default", partition: -1, offset: 100 }
        ).to_json
      end

      before do
        produce(errors_topic, error_report, partition: 0)

        get "errors/0/0"
      end

      it "expect no Explorer links to be built with the negative partition" do
        assert_ok
        assert_body('href="/explorer/topics/default"')
        refute_body("/explorer/topics/default/-1")
      end
    end

    context "when visiting a producer dispatch error with a delivery outcome" do
      let(:error_report) do
        Fixtures.errors_json.merge(
          type: "librdkafka.dispatch_error",
          details: {
            topic: "default",
            partition: 2,
            offset: -1,
            delivery_status: Rdkafka::Bindings::RD_KAFKA_MSG_STATUS_POSSIBLY_PERSISTED,
            latency_ms: 12.35,
            broker_id: 1
          }
        ).to_json
      end

      before do
        produce(errors_topic, error_report, partition: 0)
        get "errors/0/0"
      end

      it "expect to render the delivery outcome details" do
        assert_ok
        assert_body('<span class="badge badge-warning">possibly persisted</span>')
        assert_body("details.latency_ms")
        assert_body("12.35")
        assert_body("details.broker_id")
      end
    end

    context "when visiting a producer dispatch error with an unknown delivery status" do
      let(:error_report) do
        Fixtures.errors_json.merge(
          type: "librdkafka.dispatch_error",
          details: { topic: "default", partition: 2, offset: -1, delivery_status: "<b>x</b>" }
        ).to_json
      end

      before do
        produce(errors_topic, error_report, partition: 0)
        get "errors/0/0"
      end

      it "expect to render it escaped in a neutral badge" do
        assert_ok
        assert_body('<span class="badge badge-secondary">&lt;b&gt;x&lt;/b&gt;</span>')
        refute_body("<b>x</b>")
      end
    end

    context "when visiting error offset with a transactional record in range" do
      before do
        produce(errors_topic, error_report, partition: 0, type: :transactional)

        get "errors/0/1"
      end

      it do
        assert_ok
        refute_body("shinra:1555833:4e8f7174ae53")
        refute_body("StandardError")
        assert_body(breadcrumbs)
        assert_body(pagination)
        assert_body("The message has been removed")
        refute_body("This feature is available only")
      end
    end

    context "when visiting offset on transactional above watermark" do
      before do
        produce(errors_topic, error_report, partition: 0, type: :transactional)

        get "errors/0/2"
      end

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end

    context "when viewing an error but having a different one in the offset" do
      before { get "errors/0/0?offset=1" }

      it "expect to redirect to the one from the offset" do
        assert_equal(302, response.status)
        assert_includes(response.headers["location"], "errors/0/1")
      end
    end
  end
end
