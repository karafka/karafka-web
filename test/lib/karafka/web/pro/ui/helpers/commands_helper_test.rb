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
  let(:helper) { Class.new { include Karafka::Web::Pro::Ui::Helpers::CommandsHelper }.new }

  let(:dispatcher) { Karafka::Web::Pro::Commanding::Dispatcher }

  let(:valid_payload) do
    {
      schema_version: dispatcher::SCHEMA_VERSION,
      type: "request",
      command: { name: "consumers.quiet" },
      dispatched_at: 1_712_518_179.6
    }
  end

  # Builds a message-like double whose `#payload` returns the given value
  def msg_double(payload)
    obj = Object.new
    obj.define_singleton_method(:payload) { payload }
    obj
  end

  describe "#displayable_command" do
    it "returns the payload for a request command" do
      assert_equal(valid_payload, helper.displayable_command(msg_double(valid_payload)))
    end

    it "returns the payload for a result command with a process" do
      payload = valid_payload.merge(type: "result", process: { id: "shinra:1:1" })

      assert_equal(payload, helper.displayable_command(msg_double(payload)))
    end

    it "returns false for a tombstone (nil payload)" do
      refute(helper.displayable_command(msg_double(nil)))
    end

    it "returns false when the payload is not a hash" do
      refute(helper.displayable_command(msg_double([1])))
    end

    it "returns false when the schema version does not match" do
      refute(helper.displayable_command(msg_double(valid_payload.merge(schema_version: "0.0.1"))))
    end

    it "returns false when the type is unknown" do
      refute(helper.displayable_command(msg_double(valid_payload.merge(type: "unknown"))))
    end

    it "returns false when the command key is not a hash" do
      refute(helper.displayable_command(msg_double(valid_payload.merge(command: "quiet"))))
    end

    it "returns false when dispatched_at is not a number" do
      refute(helper.displayable_command(msg_double(valid_payload.merge(dispatched_at: "now"))))
    end

    it "returns false for a result without a process hash" do
      refute(helper.displayable_command(msg_double(valid_payload.merge(type: "result"))))
    end

    it "returns false for an acceptance without a process hash" do
      refute(helper.displayable_command(msg_double(valid_payload.merge(type: "acceptance"))))
    end

    it "returns false for a result whose process has no id" do
      payload = valid_payload.merge(type: "result", process: {})

      refute(helper.displayable_command(msg_double(payload)))
    end

    it "returns false for a result whose process id is not a string" do
      payload = valid_payload.merge(type: "result", process: { id: 5 })

      refute(helper.displayable_command(msg_double(payload)))
    end

    it "returns false for a trace result whose result is not a hash of hashes" do
      payload = valid_payload.merge(
        type: "result",
        command: { name: "consumers.trace" },
        process: { id: "shinra:1:1" },
        result: { "thread" => "not-a-hash" }
      )

      refute(helper.displayable_command(msg_double(payload)))
    end

    it "returns the payload for a trace result with a backtrace hash" do
      payload = valid_payload.merge(
        type: "result",
        command: { name: "consumers.trace" },
        process: { id: "shinra:1:1" },
        result: { "thread" => { backtrace: "frame" } }
      )

      assert_equal(payload, helper.displayable_command(msg_double(payload)))
    end

    it "returns the payload for a trace request, which carries no result" do
      payload = valid_payload.merge(command: { name: "consumers.trace" })

      assert_equal(payload, helper.displayable_command(msg_double(payload)))
    end
  end
end
