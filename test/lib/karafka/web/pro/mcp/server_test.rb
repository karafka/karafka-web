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

  let(:server) { described_class.new(Karafka::Web::Pro::Mcp::Audit.new({})) }
  let(:response) { server.call(request.is_a?(String) ? request : request.to_json) }
  let(:status) { response[0] }
  let(:payload) { JSON.parse(response[2].join) }
  let(:result) { payload.fetch("result") }
  let(:rpc_error) { payload.fetch("error") }
  let(:params) { nil }
  let(:request) do
    message = { jsonrpc: "2.0", id: 1, method: rpc_method }
    message[:params] = params if params
    message
  end

  def code(type)
    described_class::ERRORS.fetch(type)
  end

  context "when body is not JSON" do
    let(:request) { "{" }

    it { assert_equal(code(:parse), rpc_error["code"]) }
  end

  context "when body is a batch" do
    let(:request) { [{ jsonrpc: "2.0", id: 1, method: "ping" }] }

    it { assert_equal(code(:invalid_request), rpc_error["code"]) }
  end

  context "when jsonrpc version is missing" do
    let(:request) { { id: 1, method: "ping" } }

    it { assert_equal(code(:invalid_request), rpc_error["code"]) }
  end

  context "when request id is null" do
    let(:request) { { jsonrpc: "2.0", id: nil, method: "ping" } }

    it { assert_equal(code(:invalid_request), rpc_error["code"]) }
  end

  context "when request id is neither a string nor a number" do
    %w[true [] {} 1.5].each do |id|
      context "when it is #{id}" do
        let(:request) { { jsonrpc: "2.0", id: JSON.parse(id), method: "ping" } }

        it do
          assert_equal(code(:invalid_request), rpc_error["code"])
          assert_nil(payload["id"])
        end
      end
    end
  end

  context "when method is not a string" do
    let(:request) { { jsonrpc: "2.0", id: 1, method: 1 } }

    it { assert_equal(code(:invalid_request), rpc_error["code"]) }
  end

  context "when sending a notification" do
    let(:request) { { jsonrpc: "2.0", method: "notifications/initialized" } }

    it "accepts it with no body" do
      assert_equal(202, status)
      assert_empty(response[2])
    end
  end

  context "when sending a response" do
    let(:request) { { jsonrpc: "2.0", id: 1, result: {} } }

    it { assert_equal(202, status) }
  end

  context "when method is unknown" do
    let(:rpc_method) { "resources/list" }

    it { assert_equal(code(:method_not_found), rpc_error["code"]) }
  end

  context "when params are not an object" do
    let(:request) { { jsonrpc: "2.0", id: 7, method: "ping", params: [] } }

    it do
      assert_equal(code(:invalid_params), rpc_error["code"])
      assert_equal(7, payload["id"])
    end
  end

  context "when params are false or null" do
    [false, nil].each do |value|
      context "when they are #{value.inspect}" do
        let(:request) { { jsonrpc: "2.0", id: 7, method: "ping", params: value } }

        it { assert_equal(code(:invalid_params), rpc_error["code"]) }
      end
    end
  end

  context "when pinging" do
    let(:request) { { jsonrpc: "2.0", id: "abc", method: "ping" } }

    it do
      assert_equal({}, result)
      assert_equal("abc", payload["id"])
    end
  end

  describe "initialize" do
    let(:rpc_method) { "initialize" }
    let(:params) { { protocolVersion: version, capabilities: {} } }

    context "when client asks for a supported version" do
      let(:version) { "2025-06-18" }

      it do
        assert_equal("2025-06-18", result["protocolVersion"])
        assert_equal({ "tools" => {} }, result["capabilities"])
        assert_equal("karafka-web", result.dig("serverInfo", "name"))
        assert_equal(Karafka::Web::VERSION, result.dig("serverInfo", "version"))
        assert_includes(result["instructions"], "untrusted")
      end
    end

    context "when client asks for an unknown version" do
      let(:version) { "2030-01-01" }

      it { assert_equal("2025-11-25", result["protocolVersion"]) }
    end

    context "when client asks for a version with JSON-RPC batches" do
      let(:version) { "2025-03-26" }

      it { assert_equal("2025-11-25", result["protocolVersion"]) }
    end
  end

  describe "tools/list" do
    let(:rpc_method) { "tools/list" }
    let(:tools) { result.fetch("tools") }

    it "lists the read-only tools" do
      assert_equal(
        %w[
          karafka_status karafka_overview karafka_metrics karafka_health karafka_cluster_lags
          karafka_partitions karafka_processes karafka_consumer_groups karafka_topics
          karafka_topic_configs karafka_routing karafka_routing_topic karafka_recurring_tasks
          karafka_dead_letter_queues karafka_errors_list karafka_error
        ],
        tools.map { |tool| tool["name"] }
      )

      tools.each do |tool|
        assert_equal("object", tool.dig("inputSchema", "type"))
        assert(tool.dig("annotations", "readOnlyHint"))
      end
    end

    context "when all the tools are enabled" do
      let(:names) { tools.map { |tool| tool["name"] } }
      let(:requested) { [] }
      let(:policy) { ->(_env) { true } }

      before do
        Karafka::Web.config.mcp.messages.active = true
        Karafka::Web.config.mcp.changing_tools = described_class.changing_tool_names
        Karafka::Web.config.commanding.active = true
        Karafka::Web.config.ui.topics.management.active = true

        decide = policy
        seen = requested
        requests_policy = Class.new(Karafka::Web::Pro::Ui::Lib::Policies::Requests) do
          define_method(:allow?) do |env|
            seen << env.values_at("REQUEST_METHOD", "PATH_INFO")
            decide.call(env)
          end
        end

        Karafka::Web.config.ui.policies.stubs(:requests).returns(requests_policy.new)
      end

      after do
        Karafka::Web.config.mcp.messages.active = false
        Karafka::Web.config.mcp.changing_tools = []
        Karafka::Web.config.commanding.active = false
        Karafka::Web.config.ui.topics.management.active = true
      end

      it "lists all of them and checks each one with placeholders in its Web UI path" do
        assert_equal(38, names.size)
        assert_equal(38, requested.size)
        assert_includes(requested, ["GET", "/status"])
        assert_includes(requested, ["DELETE", "/topics/*"])
        assert_includes(requested, ["GET", "/explorer/topics/*/0/0"])
        assert_includes(requested, ["POST", "/consumers/partitions/*/*/0/pause"])
      end

      context "when the requests policy allows only reading" do
        let(:policy) { ->(env) { env["REQUEST_METHOD"] == "GET" } }

        it "lists no changing tools" do
          assert_equal(19, names.size)
          assert(tools.all? { |tool| tool.dig("annotations", "readOnlyHint") })
        end
      end

      context "when the requests policy denies a part of the Web UI" do
        let(:policy) { ->(env) { !env["PATH_INFO"].start_with?("/explorer") } }

        it "lists none of its tools" do
          assert_equal(
            %w[
              karafka_publish_message karafka_republish_message karafka_delete_messages
              karafka_topic_messages karafka_message
            ],
            described_class.const_get(:TOOLS).keys - names
          )
        end
      end

      context "when the requests policy denies only one topic" do
        let(:policy) { ->(env) { !env["PATH_INFO"].include?("/payments") } }

        it { assert_equal(38, names.size) }
      end

      context "when the requests policy fails" do
        let(:policy) { ->(_env) { raise "policy" } }

        it { assert_empty(names) }
      end

      context "when commanding is disabled" do
        before { Karafka::Web.config.commanding.active = false }

        it "does not list the tools that send commands to consumers or read their results" do
          missing = described_class.const_get(:TOOLS).keys - names

          assert_equal(11, missing.size)
          assert_includes(missing, "karafka_command_results")
          assert_includes(missing, "karafka_pause_topic")
          assert_includes(missing, "karafka_stop_process")
        end
      end

      context "when the topics management is disabled" do
        before { Karafka::Web.config.ui.topics.management.active = false }

        it do
          assert_equal(
            %w[karafka_repartition_topic karafka_delete_topic],
            described_class.const_get(:TOOLS).keys - names
          )
        end
      end

      context "when commanding is disabled in the runtime settings" do
        before do
          Karafka::Web.config.ui.settings.active = true
          Karafka::Web::Pro::Settings::Store.stubs(:current).returns(
            { version: 1, settings: { commanding: { active: false } } }
          )
        end

        it "does not list the tools that send commands to consumers or read their results" do
          missing = described_class.const_get(:TOOLS).keys - names

          assert_equal(11, missing.size)
          assert_includes(missing, "karafka_pause_topic")
          assert_includes(missing, "karafka_stop_process")
        end
      end

      context "when the topics management is disabled in the runtime settings" do
        before do
          Karafka::Web.config.ui.settings.active = true
          Karafka::Web::Pro::Settings::Store.stubs(:current).returns(
            { version: 1, settings: { ui: { topics: { management: { active: false } } } } }
          )
        end

        it do
          assert_equal(
            %w[karafka_repartition_topic karafka_delete_topic],
            described_class.const_get(:TOOLS).keys - names
          )
        end
      end
    end

    context "when messages tools are enabled" do
      before { Karafka::Web.config.mcp.messages.active = true }

      after { Karafka::Web.config.mcp.messages.active = false }

      it "lists them after the other read-only tools" do
        assert_equal(
          %w[karafka_topic_messages karafka_message],
          tools.map { |tool| tool["name"] }.last(2)
        )

        tools.each { |tool| assert(tool.dig("annotations", "readOnlyHint")) }
      end
    end

    context "when changing tools are enabled and runtime settings are on" do
      let(:settings_store) { Karafka::Web::Pro::Settings::Store }

      before do
        Karafka::Web.config.mcp.changing_tools = %w[karafka_pause_topic karafka_delete_topic]
        Karafka::Web.config.ui.settings.active = true
        Karafka::Web.config.commanding.active = true
      end

      after do
        Karafka::Web.config.mcp.changing_tools = []
        Karafka::Web.config.commanding.active = false
      end

      context "when the settings disable one of them" do
        before do
          settings_store.stubs(:current).returns(
            { version: 1, settings: { mcp: { disabled_changing_tools: %w[karafka_delete_topic] } } }
          )
        end

        it "lists only the one they keep" do
          names = tools.map { |tool| tool["name"] }

          assert_includes(names, "karafka_pause_topic")
          refute_includes(names, "karafka_delete_topic")
        end
      end

      context "when the settings cannot be read" do
        before { settings_store.stubs(:current).returns(false) }

        it "lists none of them" do
          names = tools.map { |tool| tool["name"] }

          refute_includes(names, "karafka_pause_topic")
          refute_includes(names, "karafka_delete_topic")
        end
      end
    end

    it "requires error coordinates for the error details" do
      error_tool = tools.find { |tool| tool["name"] == "karafka_error" }

      assert_equal(%w[partition offset], error_tool.dig("inputSchema", "required"))
    end
  end

  describe "tools/call" do
    let(:rpc_method) { "tools/call" }
    let(:params) { { name: tool_name, arguments: arguments } }
    let(:tool_name) { "karafka_overview" }
    let(:arguments) { {} }

    context "when tool is unknown" do
      let(:tool_name) { "karafka_unknown" }

      it { assert_equal(code(:invalid_params), rpc_error["code"]) }
    end

    context "when arguments are not an object" do
      let(:arguments) { [] }

      it { assert_equal(code(:invalid_params), rpc_error["code"]) }
    end

    context "when arguments are false or null" do
      [false, nil].each do |value|
        context "when they are #{value.inspect}" do
          let(:arguments) { value }

          it { assert_equal(code(:invalid_params), rpc_error["code"]) }
        end
      end
    end

    context "when arguments are omitted" do
      let(:params) { { name: tool_name } }

      it { refute(result["isError"]) }
    end

    context "when arguments do not pass the tool contract" do
      let(:arguments) { { what: 1 } }

      it do
        assert_equal("arguments contain an unknown argument", tool_error)
      end
    end

    context "when tool fails unexpectedly" do
      before { Karafka::Web::Ui::Models::ConsumersState.stubs(:current!).raises(StandardError) }

      it { assert_equal(code(:internal), rpc_error["code"]) }
    end

    context "when messages tool is disabled" do
      let(:tool_name) { "karafka_topic_messages" }

      it do
        assert_equal(
          "Tool karafka_topic_messages is disabled: the application has to set config.mcp.messages.active",
          tool_error
        )
      end
    end

    context "when messages tool is disabled in the runtime settings" do
      let(:tool_name) { "karafka_topic_messages" }

      before do
        Karafka::Web.config.mcp.messages.active = true
        Karafka::Web.config.ui.settings.active = true
        Karafka::Web::Pro::Settings::Store.stubs(:current).returns(
          { version: 1, settings: { mcp: { messages: { active: false } } } }
        )
      end

      after { Karafka::Web.config.mcp.messages.active = false }

      it do
        assert_equal(
          "Tool karafka_topic_messages is disabled in the runtime settings of the Web UI",
          tool_error
        )
      end
    end

    context "when messages tool is enabled" do
      let(:tool_name) { "karafka_topic_messages" }

      before { Karafka::Web.config.mcp.messages.active = true }

      after { Karafka::Web.config.mcp.messages.active = false }

      let(:arguments) { { topic_name: create_topic, partition: 0 } }

      it { assert_kind_of(Array, data.fetch("messages")) }
    end

    context "when the requests policy denies the Web UI page of the tool" do
      let(:requested) { [] }

      before do
        Karafka::Web.config.ui.policies.requests
          .stubs(:allow?)
          .with { |env| requested << env.values_at("REQUEST_METHOD", "PATH_INFO") }
          .returns(false)
      end

      {
        "karafka_status" => [{}, "/status"],
        "karafka_overview" => [{}, "/dashboard"],
        "karafka_health" => [{}, "/health/topics"],
        "karafka_routing" => [{}, "/routing"],
        "karafka_topic_configs" => [{ topic_name: "orders" }, "/topics/orders/config"],
        "karafka_errors_list" => [{}, "/errors"],
        "karafka_error" => [{ partition: 1, offset: 5 }, "/errors/1/5"]
      }.each do |name, (tool_arguments, path)|
        context "when it is #{name}" do
          let(:tool_name) { name }
          let(:arguments) { tool_arguments }

          it "refuses the call" do
            assert_equal("The requests policy denies GET #{path}", tool_error)
            assert_equal([["GET", path]], requested)
          end
        end
      end
    end

    context "when tool works" do
      it "returns its result" do
        refute(result["isError"])
        assert(data.fetch("counters").key?("messages"))
      end
    end
  end

  describe "audit log" do
    let(:server) { described_class.new(Karafka::Web::Pro::Mcp::Audit.new(env)) }
    let(:env) { { "REMOTE_ADDR" => "10.0.0.2", "HTTP_USER_AGENT" => "agent/2.0" } }
    let(:audit_topic) { shared_topic(:audit) }
    let(:rpc_method) { "tools/call" }
    let(:params) { { name: tool_name, arguments: arguments } }
    let(:tool_name) { "karafka_overview" }
    let(:arguments) { {} }
    let(:records) do
      Karafka.producer.client.flush

      messages_since_start(audit_topic).map { |message| JSON.parse(message.raw_payload) }
    end
    let(:failing) { stub }
    let(:executions) { [] }
    let(:changing_tool) do
      calls = executions

      contract = Class.new(Karafka::Web::Pro::Mcp::Tools::Contracts::Base) do
        arguments(:topic)

        required(:topic) { |val| val.is_a?(String) }
      end

      Class.new(Karafka::Web::Pro::Mcp::Tools::Base) do
        tool(
          "karafka_test_change",
          "Test changing tool",
          contract: contract.new,
          operation: :delete_records
        )

        define_method(:topics) { [@arguments[:topic]] }
        define_method(:ui_request) { ["DELETE", "/topics/#{@arguments[:topic]}"] }

        define_method(:fetch) do
          calls << @arguments[:topic]
          { topic: @arguments[:topic], deleted: 3 }
        end
      end
    end

    before do
      Karafka::Web.config.topics.trails.name = audit_topic
      failing.stubs(:produce_sync).raises(WaterDrop::Errors::ProduceError)
      failing.stubs(:produce_async).raises(WaterDrop::Errors::ProduceError)
    end

    after { Karafka::Web.config.mcp.audit.fail_closed_reads = false }

    context "when read-only tool works" do
      it "writes one result record" do
        refute(result["isError"])
        assert_equal(1, records.size)
        assert_equal("result", records.first["type"])
        assert_equal("karafka_overview", records.first["action"])
        assert_equal("ok", records.first["outcome"])
        assert_equal("10.0.0.2", records.first.dig("actor", "remote_ip"))
        assert_kind_of(Float, records.first["duration"])
      end
    end

    context "when messages tool is disabled" do
      let(:tool_name) { "karafka_message" }
      let(:arguments) { { topic_name: audit_topic, partition: 0, offset: 0 } }

      it "writes the rejection" do
        assert_includes(tool_error, "is disabled")
        assert_equal(1, records.size)
        assert_equal("karafka_message", records.first["action"])
        assert_equal("rejected", records.first["outcome"])
      end
    end

    context "when messages tools work" do
      let(:messages_topic) { create_topic }

      before do
        Karafka::Web.config.mcp.messages.active = true
        produce(messages_topic, "jane@example.com", key: "user-jane@example.com")
      end

      after { Karafka::Web.config.mcp.messages.active = false }

      {
        "karafka_dead_letter_queues" => ->(_topic) { {} },
        "karafka_topic_messages" => ->(topic) { { topic_name: topic, partition: 0 } },
        "karafka_message" => ->(topic) { { topic_name: topic, partition: 0, offset: 0 } }
      }.each do |name, build_arguments|
        context "when calling #{name}" do
          let(:tool_name) { name }
          let(:arguments) { build_arguments.call(messages_topic) }

          it "writes one result record without the message data" do
            refute(result["isError"])
            assert_equal(1, records.size)
            assert_equal(name, records.first["action"])
            assert_equal("ok", records.first["outcome"])
            refute_includes(records.first.to_json, "jane@example.com")
          end
        end
      end
    end

    context "when read-only tool returns a tool error" do
      let(:tool_name) { "karafka_error" }
      let(:arguments) { { partition: 0, offset: 1_000_000 } }

      it "writes the tool error with its message" do
        assert(result["isError"])
        assert_equal(1, records.size)
        assert_equal("tool_error", records.first["outcome"])
        assert_equal(result.dig("content", 0, "text"), records.first["error"])
      end
    end

    context "when read-only tool fails unexpectedly" do
      before { Karafka::Web::Ui::Models::ConsumersState.stubs(:current!).raises(StandardError) }

      it "writes the exception class" do
        assert_equal(code(:internal), rpc_error["code"])
        assert_equal(1, records.size)
        assert_equal("exception", records.first["outcome"])
        assert_equal("StandardError", records.first["error"])
      end
    end

    context "when tool is unknown" do
      let(:tool_name) { "karafka_unknown" }

      it "writes the rejection" do
        assert_equal(code(:invalid_params), rpc_error["code"])
        assert_equal(1, records.size)
        assert_equal("rejected", records.first["outcome"])
        assert_equal("karafka_unknown", records.first["action"])
        assert_equal("Unknown tool: karafka_unknown", records.first["error"])
      end
    end

    context "when unknown tool name is huge" do
      let(:tool_name) { "x" * 5_000 }

      it "writes the rejection with the name and the error cut" do
        assert_equal(code(:invalid_params), rpc_error["code"])
        assert_equal(1, records.size)
        assert_equal(1_027, records.first["action"].size)
        assert_equal(1_027, records.first["error"].size)
        assert(records.first["error"].start_with?("Unknown tool: xxx"))
        assert(records.first["error"].end_with?("..."))
      end
    end

    context "when arguments do not pass the tool contract" do
      let(:arguments) { { what: 1 } }

      it "writes the rejection with the arguments" do
        assert(tool_error)
        assert_equal("rejected", records.first["outcome"])
        assert_equal({ "what" => 1 }, records.first["arguments"])
      end
    end

    context "when tool arguments are not an object" do
      let(:arguments) { [1, 2] }

      it "writes the rejection with the arguments" do
        assert_equal(code(:invalid_params), rpc_error["code"])
        assert_equal(%w[rejected], records.map { |record| record["outcome"] })
        assert_equal("Invalid arguments", records.first["error"])
        assert_equal([1, 2], records.first["arguments"])
      end
    end

    context "when tool is unknown and reads fail closed" do
      let(:tool_name) { "karafka_unknown" }

      before { Karafka::Web.config.mcp.audit.fail_closed_reads = true }

      it "waits for the rejection write" do
        Karafka::Web.producers.fully_acked.expects(:produce_sync).once
        Karafka::Web.producers.fully_acked.expects(:produce_async).never

        assert_equal(code(:invalid_params), rpc_error["code"])
      end
    end

    context "when actor callable raises" do
      before { Karafka::Web.config.mcp.audit.actor = ->(_env) { raise ArgumentError } }

      after { Karafka::Web.config.mcp.audit.actor = nil }

      it "answers the read and records it with the request actor" do
        refute(result["isError"])
        assert_equal("ok", records.first["outcome"])
        assert_equal("ArgumentError", records.first.dig("actor", "actor_error"))
        assert_equal("10.0.0.2", records.first.dig("actor", "remote_ip"))
      end

      it "records a policy denial" do
        server.denied(request.to_json)

        assert_equal(%w[rejected], records.map { |record| record["outcome"] })
      end
    end

    context "when tools/call params are not an object" do
      let(:params) { nil }
      let(:request) { { jsonrpc: "2.0", id: 1, method: "tools/call", params: [] } }

      it "writes the rejection" do
        assert_equal(code(:invalid_params), rpc_error["code"])
        assert_equal("rejected", records.first["outcome"])
      end
    end

    context "when the requests policy denied the call" do
      before { server.denied(request.to_json) }

      it "writes the rejection" do
        assert_equal(1, records.size)
        assert_equal("rejected", records.first["outcome"])
        assert_equal("Forbidden", records.first["error"])
        assert_equal("karafka_overview", records.first["action"])
      end
    end

    context "when read-only audit write fails" do
      before { Karafka::Web.producers.stubs(:fully_acked).returns(failing) }

      it "still answers" do
        refute(result["isError"])
        assert(data.fetch("counters").key?("messages"))
      end

      context "when reads fail closed" do
        before do
          Karafka::Web.config.mcp.audit.fail_closed_reads = true
        end

        it "refuses the result" do
          assert_equal(code(:internal), rpc_error["code"])
          assert_equal("Audit log is not available", rpc_error["message"])
        end
      end
    end

    context "when a destructive tool is called while the runtime settings cannot be read" do
      let(:tool_name) { "karafka_delete_topic" }
      let(:arguments) { { topic: "orders" } }

      before do
        Karafka::Web.config.mcp.changing_tools = [tool_name]
        Karafka::Web.config.ui.settings.active = true
        Karafka::Web::Pro::Settings::Store.stubs(:current).returns(false)
        Karafka::Admin.expects(:delete_topic).never
      end

      after { Karafka::Web.config.mcp.changing_tools = [] }

      it "refuses it and writes a rejected record" do
        assert_equal("Tool karafka_delete_topic is disabled in the runtime settings of the Web UI", tool_error)
        assert_equal(%w[rejected], records.map { |record| record["outcome"] })
        assert_equal(tool_name, records.last["action"])
      end
    end

    context "when changing tool is called" do
      let(:tool_name) { "karafka_test_change" }
      let(:arguments) { { topic: "orders" } }

      before do
        changing_tool.stubs(:available?).returns(true)
        described_class
          .any_instance
          .stubs(:tools)
          .returns({ "karafka_test_change" => changing_tool })
      end

      it "writes the intent before acting and the outcome after" do
        refute(result["isError"])
        assert_equal(%w[orders], executions)
        assert_equal(%w[intent result], records.map { |record| record["type"] })
        assert_equal(1, records.map { |record| record["call_id"] }.uniq.size)
        assert_equal("ok", records.last["outcome"])
        assert_equal({ "topic" => "orders", "deleted" => 3 }, records.last["summary"])
      end

      it "waits for the intent and the outcome writes on the acks: all producer" do
        Karafka::Web.producers.fully_acked.expects(:produce_sync).twice
        Karafka::Web.producers.fully_acked.expects(:produce_async).never

        refute(result["isError"])
        assert_equal(%w[orders], executions)
      end

      context "when actor callable raises" do
        before { Karafka::Web.config.mcp.audit.actor = ->(_env) { raise ArgumentError } }

        after { Karafka::Web.config.mcp.audit.actor = nil }

        it "refuses the call without acting and writes the rejection" do
          assert_equal("Audit log is not available, the call was refused", rpc_error["message"])
          assert_empty(executions)
          assert_equal(%w[rejected], records.map { |record| record["outcome"] })
          assert_equal("ArgumentError", records.first.dig("actor", "actor_error"))
        end
      end

      context "when the requests policy denies the matching Web UI request" do
        let(:server) do
          described_class.new(Karafka::Web::Pro::Mcp::Audit.new(env), env.merge("PATH_INFO" => "/"))
        end
        let(:requested) { [] }

        before do
          Karafka::Web.config.ui.policies.requests
            .stubs(:allow?)
            .with { |request_env| (requested << request_env).size.positive? }
            .returns(false)
        end

        it "refuses the call without acting and checks the request env" do
          assert_equal("The requests policy denies DELETE /topics/orders", tool_error)
          assert_empty(executions)
          assert_equal(%w[rejected], records.map { |record| record["outcome"] })
          assert_equal("10.0.0.2", requested.first["REMOTE_ADDR"])
          assert_equal("/topics/orders", requested.first["PATH_INFO"])
          assert_equal("/topics/orders", Rack::Request.new(requested.first).path)
        end

        context "when the Web UI is mounted under a path" do
          let(:env) do
            {
              "REMOTE_ADDR" => "10.0.0.2",
              "SCRIPT_NAME" => "/karafka/mcp",
              "REQUEST_URI" => "/karafka/mcp",
              "REQUEST_PATH" => "/karafka/mcp"
            }
          end

          before { Karafka::Web.config.mcp.web_ui_path = "/karafka" }

          after { Karafka::Web.config.mcp.web_ui_path = "" }

          it "presents the Web UI request under that path" do
            assert(tool_error)

            request = Rack::Request.new(requested.first)

            assert(request.delete?)
            assert_equal("/karafka/topics/orders", request.path)
            assert_equal("/karafka/topics/orders", request.fullpath)
            assert_equal("/karafka/topics/orders", requested.first["REQUEST_URI"])
            assert_equal("/karafka/topics/orders", requested.first["REQUEST_PATH"])
          end
        end
      end

      context "when authorizing raises" do
        before { changing_tool.any_instance.stubs(:authorize!).raises(ArgumentError) }

        it "refuses the call without acting and writes the exception" do
          assert_equal(code(:internal), rpc_error["code"])
          assert_empty(executions)
          assert_equal(%w[exception], records.map { |record| record["outcome"] })
          assert_equal("ArgumentError", records.first["error"])
        end
      end

      context "when it fails unexpectedly" do
        before { changing_tool.any_instance.stubs(:fetch).raises(StandardError) }

        it "warns the agent that the change may have been made" do
          assert_includes(tool_error, "The change may have been made")
          assert_equal(%w[intent result], records.map { |record| record["type"] })
          assert_equal("exception", records.last["outcome"])
        end
      end

      context "when tool does not name the topics it changes" do
        before { changing_tool.any_instance.stubs(:topics).returns([]) }

        it "refuses the call without acting" do
          assert(tool_error)
          assert_empty(executions)
          assert_equal(%w[rejected], records.map { |record| record["outcome"] })
        end
      end

      it "is not marked read-only" do
        refute(changing_tool.definition.dig(:annotations, :readOnlyHint))
      end

      context "when the intent cannot be written" do
        before { Karafka::Web.producers.stubs(:fully_acked).returns(failing) }

        it "refuses the call without acting" do
          assert_equal(code(:internal), rpc_error["code"])
          assert_equal("Audit log is not available, the call was refused", rpc_error["message"])
          assert_empty(executions)
          assert_empty(records)
        end
      end

      context "when it targets the audit topic" do
        let(:arguments) { { topic: audit_topic } }

        it "refuses the call without acting and writes the rejection" do
          assert_equal("The trails topic cannot be changed through MCP", tool_error)
          assert_empty(executions)
          assert_equal(%w[rejected], records.map { |record| record["outcome"] })
        end
      end
    end
  end
end
