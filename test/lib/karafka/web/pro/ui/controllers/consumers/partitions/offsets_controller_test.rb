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
  let(:consumer_group_id) { "example_app6_app" }
  let(:topic_name) { "default" }
  let(:partition_id) { 0 }
  let(:commands_topic) { create_topic }
  let(:form) { "<form" }

  # @return [Karafka::Web::Ui::Models::Process] running process from a fresh copy of the
  #   reports fixture
  def build_process
    Karafka::Web::Ui::Models::Process.new(Fixtures.consumers_reports_json)
  end

  before do
    topics_config.consumers.states.name = states_topic
    topics_config.consumers.reports.name = reports_topic
    topics_config.consumers.commands.name = commands_topic

    produce(states_topic, Fixtures.consumers_states_file)
    produce(reports_topic, Fixtures.consumers_reports_file)
  end

  describe "#edit" do
    let(:edit_path) do
      [
        "consumers",
        "partitions",
        consumer_group_id,
        topic_name,
        partition_id,
        "offset",
        "edit"
      ].join("/")
    end

    before { get(edit_path) }

    context "when a process exists and is running" do
      it "expect to include relevant details" do
        assert_ok
        assert_title("Edit Offset - #{consumer_group_id} - #{topic_name}-[#{partition_id}]")
        assert_body(consumer_group_id)
        assert_body(topic_name)
        assert_body(partition_id.to_s)
        assert_body("New Offset:")
        assert_body("Prevent Overtaking:")
        assert_body("Resume Immediately:")
        assert_body("checkbox")
        assert_body("Adjust Offset")
        assert_body(form)
        assert_body("High Offset:")
        assert_body("Low Offset:")
        assert_body("EOF Offset:")
        assert_body("Committed Offset:")
        assert_body("Stored Offset:")
        assert_body("Lag:")
        assert_body("Running Consumer Process Operation")
        assert_body("Takes effect during the next poll operation")
        assert_body("May affect message processing")
        refute_body("This Operation Cannot Be Performed")
      end
    end

    context "when consumer group does not exist" do
      let(:consumer_group_id) { "not-existing" }

      it { assert_equal(404, status) }
    end

    context "when topic is not correct" do
      let(:topic_name) { "not-existing" }

      it { assert_equal(404, status) }
    end

    context "when partition does not exist" do
      let(:partition_id) { 100 }

      it { assert_equal(404, status) }
    end

    context "when no process is running" do
      before do
        report = Fixtures.consumers_reports_json
        report[:process][:status] = "stopped"
        produce(reports_topic, report.to_json)

        get(edit_path)
      end

      it "expect to show not running error message" do
        assert_ok
        assert_body("This Operation Cannot Be Performed")
        assert_body("Consumer offsets can only be modified using Web UI when the")
        refute_body(form)
      end
    end

    context "when the process stops reporting between two reads of the active processes" do
      before do
        Karafka::Web::Ui::Models::Processes
          .stubs(:active)
          .returns([build_process], [])

        get(edit_path)

        Karafka::Web::Ui::Models::Processes.unstub(:active)
      end

      it "expect to render the form from a single read" do
        assert_ok
        assert_body(form)
        refute_body("This Operation Cannot Be Performed")
      end
    end
  end

  describe "#update" do
    let(:offset) { 100 }
    let(:prevent_overtaking) { "no" }
    let(:force_resume) { "on" }
    let(:post_path) do
      [
        "consumers",
        "partitions",
        consumer_group_id,
        topic_name,
        partition_id,
        "offset"
      ].join("/")
    end

    before do
      put(
        post_path,
        offset: offset,
        prevent_overtaking: prevent_overtaking,
        force_resume: force_resume
      )
    end

    it "expect to redirect with success message" do
      assert_equal(302, response.status)
      # Taken from referer and referer is nil in specs
      assert_includes(flash[:success], "Initiated offset adjustment to #{offset}")
    end

    it "expect to create new command in the given topic with matchers" do
      # Dispatch of commands is async, so we have to wait
      sleep(1)
      message = Karafka::Admin.read_topic(commands_topic, 0, 1, -1).first

      # Commands are broadcast to all processes, so no key
      assert_nil(message.key)
      assert_equal("1.2.0", message.payload[:schema_version])
      assert_equal("request", message.payload[:type])
      assert_match(/\A[0-9a-f-]{36}\z/, message.payload[:id])
      refute_nil(message.payload[:dispatched_at])

      command = message.payload.fetch(:command)

      assert_equal(consumer_group_id, command[:consumer_group_id])
      assert_equal(topic_name, command[:topic])
      assert_equal(0, command[:partition_id])
      assert_equal(offset, command[:offset])
      refute(command[:prevent_overtaking])
      assert(command[:force_resume])
      assert_equal("partitions.seek", command[:name])

      matchers = message.payload.fetch(:matchers)

      assert_equal(consumer_group_id, matchers[:consumer_group_id])
      assert_equal(topic_name, matchers[:topic])
      assert_equal(partition_id, matchers[:partition_id])
    end

    context "when the offset is invalid (negative)" do
      let(:offset) { -1 }

      it "redirects back with an error instead of dispatching" do
        assert_equal(302, response.status)
        assert_includes(flash[:error], "Could not adjust the offset")
        assert_includes(flash[:error], "between 0 and")
      end
    end

    context "when the offset contains invalid UTF-8 bytes" do
      let(:offset) { (+"100\xFF").force_encoding("UTF-8") }

      it "refuses the request with the 400 page and does not dispatch" do
        assert_equal(400, last_response.status)
        assert_body("Bad request.")

        sleep(1)

        assert_empty(Karafka::Admin.read_topic(commands_topic, 0, 1, -1))
      end
    end

    context "when commanding is disabled" do
      before do
        Karafka::Web.config.commanding.active = false

        put(post_path, offset: offset)
      end

      after { Karafka::Web.config.commanding.active = true }

      it "returns unauthorized status and does not dispatch" do
        refute(response.ok?)
        assert_equal(403, status)
      end
    end
  end

  describe "#edit when commanding is disabled" do
    let(:edit_path) do
      [
        "consumers",
        "partitions",
        consumer_group_id,
        topic_name,
        partition_id,
        "offset",
        "edit"
      ].join("/")
    end

    before do
      Karafka::Web.config.commanding.active = false

      get(edit_path)
    end

    after { Karafka::Web.config.commanding.active = true }

    it "returns unauthorized status" do
      refute(response.ok?)
      assert_equal(403, status)
    end
  end
end
