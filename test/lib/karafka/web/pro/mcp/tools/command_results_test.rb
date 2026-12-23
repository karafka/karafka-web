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
  include McpToolsHelper

  let(:dispatcher) { Karafka::Web::Pro::Commanding::Dispatcher }
  let(:commands_topic) { shared_topic(:commands) }
  let(:arguments) { { command_offset: command_offset } }
  let(:replies) { data.fetch("replies") }
  let(:command_offset) { dispatcher.request(command, {}, matchers: matchers).wait.offset }
  let(:command) { "consumers.trace" }
  let(:matchers) { { process_id: "p1" } }

  before do
    Karafka::Web.config.topics.trails.name = audit_topic
    Karafka::Web.config.topics.consumers.commands.name = commands_topic
    Karafka::Web.config.commanding.active = true
    command_offset
  end

  after { Karafka::Web.config.commanding.active = false }

  # @return [Integer] offset of the last reply, so the reply is readable
  def flush
    Karafka::Web.producer.flush_sync
    sleep(0.2)
  end

  context "when commanding is disabled" do
    before { Karafka::Web.config.commanding.active = false }

    it { assert_equal("Commanding is disabled", tool_error) }
  end

  context "when commanding is disabled in the runtime settings" do
    before do
      Karafka::Web.config.ui.settings.active = true
      Karafka::Web::Pro::Settings::Store.stubs(:current).returns(
        { version: 1, settings: { commanding: { active: false } } }
      )
    end

    it do
      assert_equal(
        "Commanding is disabled in the runtime settings of the Web UI",
        tool_error
      )
    end
  end

  context "when there is no reply yet" do
    it do
      assert_equal("consumers.trace", data.dig("command", "name"))
      assert_empty(replies)
    end
  end

  context "when the process sent its trace" do
    let(:threads) { { t1: { label: "Thread 1", backtrace: "a.rb:1" }, t2: { label: "Thread 2", backtrace: "b.rb:2" } } }

    before do
      dispatcher.result("consumers.trace", "p2", { t9: { label: "Other process", backtrace: "" } })
      dispatcher.result("consumers.quiet", "p1", { status: "applied" })
      dispatcher.result("consumers.trace", "p1", threads)
      flush
    end

    it "returns only the reply to this command" do
      assert_equal(1, replies.size)
      assert_equal("result", replies.first["type"])
      assert_equal("p1", replies.first["process_id"])
      assert_equal(["Thread 1", "Thread 2"], replies.first.dig("result", "threads").map { |thread| thread["label"] })
      refute(replies.first.dig("result", "truncated"))
      assert_equal(%w[replies.result], data["untrusted_fields"])
    end

    context "when the backtraces are huge" do
      let(:threads) { Array.new(5) { |i| [:"t#{i}", { label: "T#{i}", backtrace: "x" * 15_000 }] }.to_h }

      it "cuts them" do
        assert_equal(5, replies.first.dig("result", "threads_count"))
        assert_equal(2, replies.first.dig("result", "threads").size)
        assert(replies.first.dig("result", "truncated"))
      end
    end
  end

  context "when the command was for a partition" do
    let(:command) { "partitions.pause" }
    let(:matchers) { { consumer_group_id: "g1", topic: "t1", partition_id: 0 } }

    before do
      dispatcher.acceptance(command, "p1", matchers)
      dispatcher.result(command, "p1", matchers.merge(partition_id: 1, status: "applied"))
      dispatcher.result(command, "p1", matchers.merge(status: "applied"))
      flush
    end

    it "returns the replies for this partition only" do
      assert_equal(%w[acceptance result], replies.map { |reply| reply["type"] })
      assert_equal("applied", replies.last.dig("result", "status"))
      assert_equal(0, replies.last.dig("result", "partition_id"))
    end
  end

  context "when the offset is not of a command" do
    let(:command_offset) do
      dispatcher.result("consumers.quiet", "p1", { status: "applied" })
      flush
      Karafka::Admin.read_watermark_offsets(commands_topic, 0).last - 1
    end

    it { assert_includes(tool_error, "is not a command") }
  end

  context "when the offset does not exist" do
    let(:arguments) { { command_offset: command_offset + 1_000 } }

    it { assert_includes(tool_error, "No message under offset") }
  end
end
