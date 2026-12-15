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
  let(:contract) { described_class.new }

  let(:dispatcher) { Karafka::Web::Pro::Commanding::Dispatcher }

  let(:valid_payload) do
    {
      schema_version: dispatcher::SCHEMA_VERSION,
      type: "request",
      command: { name: "consumers.quiet" },
      dispatched_at: 1_712_518_179.6
    }
  end

  let(:valid_response) do
    valid_payload.merge(type: "result", process: { id: "shinra:1:1" })
  end

  it "accepts a request" do
    assert(contract.call(valid_payload).success?)
  end

  it "accepts an acceptance" do
    assert(contract.call(valid_response.merge(type: "acceptance")).success?)
  end

  it "accepts a result" do
    assert(contract.call(valid_response).success?)
  end

  it "accepts a trace result" do
    payload = valid_response.merge(
      command: { name: "consumers.trace" },
      result: { "thread" => { backtrace: "frame" } }
    )

    assert(contract.call(payload).success?)
  end

  it "accepts a trace request, which carries no result" do
    payload = valid_payload.merge(command: { name: "consumers.trace" })

    assert(contract.call(payload).success?)
  end

  it "rejects a tombstone without raising" do
    refute(contract.call(nil).success?)
  end

  it "rejects an array payload" do
    refute(contract.call([1]).success?)
  end

  it "rejects a string payload" do
    refute(contract.call("str").success?)
  end

  it "rejects a numeric payload" do
    refute(contract.call(1).success?)
  end

  context "when validating schema_version" do
    it "rejects a missing one" do
      valid_payload.delete(:schema_version)

      refute(contract.call(valid_payload).success?)
    end

    it "rejects an old one" do
      valid_payload[:schema_version] = "0.0.1"

      refute(contract.call(valid_payload).success?)
    end
  end

  context "when validating type" do
    it "rejects a missing one" do
      valid_payload.delete(:type)

      refute(contract.call(valid_payload).success?)
    end

    it "rejects an unknown one" do
      valid_response[:type] = "unknown"

      refute(contract.call(valid_response).success?)
    end
  end

  context "when validating command" do
    it "rejects a missing one" do
      valid_payload.delete(:command)

      refute(contract.call(valid_payload).success?)
    end

    it "rejects a non-hash one" do
      valid_payload[:command] = "quiet"

      refute(contract.call(valid_payload).success?)
    end
  end

  context "when validating dispatched_at" do
    it "rejects a missing one" do
      valid_payload.delete(:dispatched_at)

      refute(contract.call(valid_payload).success?)
    end

    it "rejects a non-numeric one" do
      valid_payload[:dispatched_at] = "now"

      refute(contract.call(valid_payload).success?)
    end

    it "rejects a non-finite one" do
      valid_payload[:dispatched_at] = Float::INFINITY

      refute(contract.call(valid_payload).success?)
    end
  end

  context "when validating matchers" do
    it "accepts a nil one" do
      valid_payload[:matchers] = nil

      assert(contract.call(valid_payload).success?)
    end

    it "accepts a hash one" do
      valid_payload[:matchers] = { "process_id" => "shinra:1:1" }

      assert(contract.call(valid_payload).success?)
    end

    it "accepts an array one" do
      valid_payload[:matchers] = [["process_id", "shinra:1:1"]]

      assert(contract.call(valid_payload).success?)
    end

    it "rejects a string one" do
      valid_payload[:matchers] = "x"

      refute(contract.call(valid_payload).success?)
    end

    it "rejects a numeric one" do
      valid_payload[:matchers] = 5

      refute(contract.call(valid_payload).success?)
    end

    it "rejects a boolean one" do
      valid_payload[:matchers] = true

      refute(contract.call(valid_payload).success?)
    end
  end

  context "when validating process" do
    it "accepts a request without a process" do
      assert(contract.call(valid_payload).success?)
    end

    it "rejects an acceptance without a process" do
      valid_response[:type] = "acceptance"
      valid_response.delete(:process)

      refute(contract.call(valid_response).success?)
    end

    it "rejects a response with a non-hash process" do
      valid_response[:process] = "x"

      refute(contract.call(valid_response).success?)
    end

    it "rejects a response with an empty process" do
      valid_response[:process] = {}

      refute(contract.call(valid_response).success?)
    end

    it "rejects a response with a non-string process id" do
      valid_response[:process] = { id: 5 }

      refute(contract.call(valid_response).success?)
    end
  end

  context "when validating the result of a trace result" do
    let(:trace_payload) do
      valid_response.merge(command: { name: "consumers.trace" })
    end

    it "rejects a missing one" do
      refute(contract.call(trace_payload).success?)
    end

    it "rejects a non-hash one" do
      trace_payload[:result] = "x"

      refute(contract.call(trace_payload).success?)
    end

    it "rejects one whose values are not hashes" do
      trace_payload[:result] = { "thread" => "x" }

      refute(contract.call(trace_payload).success?)
    end

    it "rejects a non-hash value next to a valid one" do
      trace_payload[:result] = { "a" => { backtrace: "f" }, "b" => "x" }

      refute(contract.call(trace_payload).success?)
    end

    it "accepts a non-trace result without a result" do
      assert(contract.call(valid_response).success?)
    end
  end
end
