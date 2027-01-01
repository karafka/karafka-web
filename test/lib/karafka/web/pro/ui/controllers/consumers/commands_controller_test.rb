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

  let(:commands_topic) { create_topic }
  let(:no_commands) { "No commands found." }

  let(:recent_button) { 'title="Display the most recent command"' }

  describe "#index" do
    context "when commands topic does not exist" do
      before do
        topics_config.consumers.commands.name = generate_topic_name

        get "consumers/commands"
      end

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end

    context "when there are no commands" do
      before do
        topics_config.consumers.commands.name = commands_topic

        get "consumers/commands"
      end

      it do
        assert_ok
        assert_title("Consumers Commands")
        refute_body(pagination)
        assert_body(breadcrumbs)
        assert_body(no_commands)
        refute_body(recent_button)
        assert_body(disabled_action("There are no commands to display"))
      end
    end

    context "when command is with a schema that does not match system one" do
      before do
        topics_config.consumers.commands.name = commands_topic
        data = Fixtures.consumers_commands_json("consumers/current")
        data[:schema_version] = "0.0.1"
        produce(commands_topic, data.to_json)
        get "consumers/commands"
      end

      it do
        assert_ok
        refute_body(no_commands)
        refute_body(pagination)
        refute_body('<span class="badge badge-primary">')
        refute_body("/consumers/shinra:1404842:f66b40c75f92/subscriptions")
        refute_body("/commands/0")
        assert_body(breadcrumbs)
        assert_body("Incompatible command schema.")
      end
    end

    [
      "unknown",
      "../details/request",
      "",
      nil
    ].each do |type|
      context "when command is a request with a #{type.inspect} type" do
        before do
          topics_config.consumers.commands.name = commands_topic
          data = Fixtures.consumers_commands_json("consumers/current")
          data[:type] = type
          produce(commands_topic, data.to_json)
          get "consumers/commands"
        end

        it do
          assert_ok
          refute_body(no_commands)
          refute_body(pagination)
          refute_body('<span class="badge badge-primary">')
          refute_body("process_id:")
          refute_body("/commands/0")
          assert_body(breadcrumbs)
          assert_body("Incompatible command schema.")
        end
      end
    end

    context "when a request with an unknown type is present next to known commands" do
      before do
        topics_config.consumers.commands.name = commands_topic

        unknown = Fixtures.consumers_commands_json("consumers/current")
        unknown[:type] = "unknown"
        unknown[:command][:name] = "<b>name</b>"
        produce(commands_topic, unknown.to_json)

        produce(
          commands_topic,
          Fixtures.consumers_commands_file("consumers/v1.2.0_trace_result.json")
        )

        get "consumers/commands"
      end

      it "expect to render the known commands and the incompatible row only for the unknown one" do
        assert_ok
        assert_body("Incompatible command schema.")
        assert_body('<span class="badge badge-success">result</span>')
        assert_body("process_id:shinra:397793:6fa3f39acf46")
        assert_body("/commands/1")
        refute_body("&lt;b&gt;name&lt;/b&gt;")
      end
    end

    context "when the topic holds a tombstone message" do
      before do
        topics_config.consumers.commands.name = commands_topic
        produce(commands_topic, nil)
        get "consumers/commands"
      end

      it do
        assert_ok
        refute_body(no_commands)
        refute_body(pagination)
        assert_body(breadcrumbs)
        assert_body("Incompatible command schema.")
      end
    end

    context "when the topic holds a compacted offset" do
      before do
        topics_config.consumers.commands.name = commands_topic
        produce(commands_topic, nil)

        Karafka::Web::Ui::Models::Message.stubs(:offset_page).returns([false, [[0, 0]], false])

        get "consumers/commands"
      end

      it do
        assert_ok
        refute_body(no_commands)
        assert_body(breadcrumbs)
        assert_body("This offset does not contain meaningful data.")
      end
    end

    [
      [1],
      "string",
      1,
      1.5,
      true
    ].each do |payload|
      context "when the topic holds a #{payload.class} json payload" do
        before do
          topics_config.consumers.commands.name = commands_topic
          produce(commands_topic, payload.to_json)
          get "consumers/commands"
        end

        it do
          assert_ok
          refute_body(no_commands)
          refute_body(pagination)
          assert_body(breadcrumbs)
          assert_body("Incompatible command schema.")
        end
      end
    end

    [
      ["an invalid JSON payload", "{invalid json", {}],
      ["a corrupt zlib payload", "this is not zlib compressed", { "zlib" => "true" }]
    ].each do |name, payload, headers|
      context "when the topic holds #{name}" do
        before do
          topics_config.consumers.commands.name = commands_topic
          produce(commands_topic, payload, headers: headers)
          get "consumers/commands"
        end

        it do
          assert_ok
          refute_body(no_commands)
          refute_body(pagination)
          assert_body(breadcrumbs)
          assert_body("Incompatible command schema.")
        end
      end
    end

    context "when the index lists a readable command" do
      before do
        topics_config.consumers.commands.name = commands_topic
        produce(commands_topic, Fixtures.consumers_commands_json("consumers/current").to_json)
        ObjectSpace.expects(:trace_object_allocations_start).never

        get "consumers/commands"
      end

      it do
        assert_ok
        refute_body(no_commands)
        refute_body("Incompatible command schema.")
        assert_body("consumers.quiet")
        assert_body("process_id:")
        assert_body("/commands/0")
      end
    end

    [
      "type",
      "schema_version",
      "command",
      "dispatched_at"
    ].each do |missing|
      context "when a request is missing the #{missing} key" do
        before do
          topics_config.consumers.commands.name = commands_topic
          data = Fixtures.consumers_commands_json("consumers/current")
          data.delete(missing.to_sym)
          produce(commands_topic, data.to_json)
          get "consumers/commands"
        end

        it do
          assert_ok
          refute_body(no_commands)
          refute_body(pagination)
          assert_body(breadcrumbs)
          assert_body("Incompatible command schema.")
        end
      end
    end

    [
      "type",
      "schema_version",
      "command",
      "dispatched_at",
      "process"
    ].each do |missing|
      context "when a result is missing the #{missing} key" do
        before do
          topics_config.consumers.commands.name = commands_topic
          data = Fixtures.consumers_commands_json("consumers/v1.2.0_trace_result")
          data.delete(missing.to_sym)
          produce(commands_topic, data.to_json)
          get "consumers/commands"
        end

        it do
          assert_ok
          refute_body(no_commands)
          refute_body(pagination)
          assert_body(breadcrumbs)
          assert_body("Incompatible command schema.")
        end
      end
    end

    context "when an acceptance is missing the process key" do
      before do
        topics_config.consumers.commands.name = commands_topic
        data = Fixtures.consumers_commands_json("consumers/v1.2.0_trace_result")
        data.delete(:process)
        data[:type] = "acceptance"
        produce(commands_topic, data.to_json)
        get "consumers/commands"
      end

      it do
        assert_ok
        refute_body(no_commands)
        refute_body(pagination)
        assert_body(breadcrumbs)
        assert_body("Incompatible command schema.")
      end
    end

    context "when an acceptance has a process without an id" do
      before do
        topics_config.consumers.commands.name = commands_topic
        data = Fixtures.consumers_commands_json("consumers/v1.2.0_trace_result")
        data[:process] = {}
        data[:type] = "acceptance"
        produce(commands_topic, data.to_json)
        get "consumers/commands"
      end

      it do
        assert_ok
        refute_body(no_commands)
        refute_body(pagination)
        assert_body(breadcrumbs)
        assert_body("Incompatible command schema.")
      end
    end

    context "when a request has string matchers" do
      before do
        topics_config.consumers.commands.name = commands_topic
        data = Fixtures.consumers_commands_json("consumers/v1.2.0_quiet")
        data[:matchers] = "x"
        produce(commands_topic, data.to_json)
        get "consumers/commands"
      end

      it do
        assert_ok
        refute_body(no_commands)
        refute_body(pagination)
        assert_body(breadcrumbs)
        assert_body("Incompatible command schema.")
      end
    end

    context "when a malformed message sits next to a valid one" do
      before do
        topics_config.consumers.commands.name = commands_topic

        produce(commands_topic, nil)
        produce(
          commands_topic,
          Fixtures.consumers_commands_file("consumers/v1.2.0_trace_result.json")
        )

        get "consumers/commands"
      end

      it "expect to render the valid command and the incompatible row only for the tombstone" do
        assert_ok
        assert_equal(1, body.scan("Incompatible command schema.").size)
        assert_body('<span class="badge badge-success">result</span>')
        assert_body("process_id:shinra:397793:6fa3f39acf46")
      end
    end

    context "when undecodable messages sit next to a valid one" do
      before do
        topics_config.consumers.commands.name = commands_topic

        produce(commands_topic, "{invalid json")
        produce(commands_topic, "this is not zlib compressed", headers: { "zlib" => "true" })
        produce(
          commands_topic,
          Fixtures.consumers_commands_file("consumers/v1.2.0_trace_result.json")
        )

        get "consumers/commands"
      end

      it "expect to render the valid command and the incompatible rows only for the undecodable ones" do
        assert_ok
        assert_equal(2, body.scan("Incompatible command schema.").size)
        assert_body('<span class="badge badge-success">result</span>')
        assert_body("process_id:shinra:397793:6fa3f39acf46")
      end
    end

    context "when the command contract check fails with an error" do
      before do
        topics_config.consumers.commands.name = commands_topic

        produce(
          commands_topic,
          Fixtures.consumers_commands_file("consumers/v1.2.0_trace_result.json")
        )

        Karafka::Web::Pro::Commanding::Contracts::Message.stubs(:new).raises(ArgumentError)

        get "consumers/commands"
      end

      it "expect it to fail the page instead of hiding it as an incompatible command" do
        refute(response.ok?)
        assert_equal(500, response.status)
      end
    end

    context "when there are active commands" do
      before { get "consumers/commands" }

      it do
        assert_ok
        refute_body(no_commands)
        refute_body(pagination)
        assert_body(breadcrumbs)
        assert_body('<span class="badge badge-primary">')
        assert_body("command")
        assert_body("quiet")
        assert_body("process_id:")
        assert_body("/commands/0")
        assert_body(recent_button)
      end
    end

    context "when commands have long matcher values and process ids" do
      before do
        topics_config.consumers.commands.name = commands_topic

        request = Fixtures.consumers_commands_json("consumers/v1.2.0_quiet", symbolize_names: false)
        produce(commands_topic, request.to_json)

        result = Fixtures.consumers_commands_json(
          "consumers/v1.2.0_trace_result",
          symbolize_names: false
        )
        result["process"]["id"] = "shinra:#{"1" * 60}:6fa3f39acf46"
        produce(commands_topic, result.to_json)

        get "consumers/commands"
      end

      it "expect to render them shortened with the full value in the title" do
        assert_ok
        assert_body('<span title="shinra:1404842:f66b40c75f92">')
        assert_body(%(<span title="shinra:#{"1" * 60}:6fa3f39acf46">))
        refute_body("&lt;span")
      end
    end

    context "when a command matcher key contains html" do
      before do
        topics_config.consumers.commands.name = commands_topic

        request = Fixtures.consumers_commands_json("consumers/v1.2.0_quiet", symbolize_names: false)
        request["matchers"] = { "<b>k</b>" => "v" }
        produce(commands_topic, request.to_json)

        get "consumers/commands"
      end

      it "expect to render the key escaped" do
        assert_ok
        assert_body("&lt;b&gt;k&lt;/b&gt;:v")
        refute_body("<b>k</b>")
      end
    end

    context "when command names contain html" do
      before do
        topics_config.consumers.commands.name = commands_topic

        %w[v1.2.0_quiet v1.2.0_trace_result].each do |fixture|
          data = Fixtures.consumers_commands_json("consumers/#{fixture}", symbolize_names: false)
          data["command"]["name"] = "<b>name</b>"
          produce(commands_topic, data.to_json)
        end

        get "consumers/commands"
      end

      it "expect to render them escaped" do
        assert_ok
        assert_body("&lt;b&gt;name&lt;/b&gt;")
        refute_body("<b>name</b>")
      end
    end

    context "when there are more commands that we fit in a single page" do
      before do
        topics_config.consumers.commands.name = commands_topic

        34.times do
          %w[
            trace
            stop
            quiet
          ].each do |type|
            data = Fixtures.consumers_commands_json(
              "consumers/v1.2.0_#{type}",
              symbolize_names: false
            )
            id = SecureRandom.uuid
            data["matchers"]["process_id"] = id
            produce(commands_topic, data.to_json)
          end
        end
      end

      context "when we visit first page" do
        before { get "consumers/commands" }

        it do
          assert_ok
          assert_body(pagination)
          assert_body("commands/99")
          assert_body("trace")
          assert_body("quiet")
          assert_body("stop")
        end
      end

      context "when we visit second page" do
        before { get "consumers/commands/overview?offset=52" }

        it do
          assert_ok
          assert_body(pagination)
          assert_body("commands/53")
          refute_body("commands/99")
          assert_body("trace")
          assert_body("quiet")
          assert_body("stop")
        end
      end

      context "when we go beyond available offsets" do
        before { get "consumers/commands/overview?offset=200" }

        it do
          assert_ok
          assert_body(pagination)
          assert_body("commands/99")
          refute_body(no_commands)
          assert_body(recent_button)
        end
      end
    end
  end

  describe "#show" do
    let(:incompatible_message) { "Incompatible Command Schema" }

    context "when visiting offset that does not exist" do
      before { get "consumers/commands/123456" }

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end

    %w[
      trace
      quiet
      stop
      quiet_all
      stop_all
    ].each do |command|
      context "when visiting #{command} command" do
        before do
          topics_config.consumers.commands.name = commands_topic
          produce(
            commands_topic,
            Fixtures.consumers_commands_file("consumers/v1.2.0_#{command}.json")
          )
          get "consumers/commands/0"
        end

        it do
          assert_ok
          assert_body(breadcrumbs)
          refute_body(pagination)
          assert_body("<td>Type</td>")
          assert_body('<code class="json"')
          # quiet_all and stop_all display just stop with a wildcard target
          assert_body("<td>consumers.#{command.split("_").first}</td>")
          refute_body(incompatible_message)
        end
      end

      context "when visiting #{command} command that is not with a compatible schema" do
        before do
          topics_config.consumers.commands.name = commands_topic
          data = Fixtures.consumers_commands_json("consumers/v1.1.0_#{command}")
          data[:schema_version] = "0.0.1"
          produce(commands_topic, data.to_json)
          get "consumers/commands/0"
        end

        it do
          assert_ok
          assert_body(breadcrumbs)
          refute_body(pagination)
          refute_body("<td>Type</td>")
          refute_body('<code class="json"')
          refute_body("<td>#{command}</td>")
          assert_body(incompatible_message)
        end
      end
    end

    context "when visiting trace result" do
      before do
        topics_config.consumers.commands.name = commands_topic
        produce(
          commands_topic,
          Fixtures.consumers_commands_file("consumers/v1.2.0_trace_result.json")
        )
        get "consumers/commands/0"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        refute_body(pagination)
        refute_body(incompatible_message)
        assert_body("rb:539:in `rd_kafka_consumer_poll")
        assert_body("Metadata")
        assert_body("trace result")
        assert_body("shinra:397793:6fa3f39acf46")
      end

      it "expect to render backtraces as plain text with gem and Ruby frames muted" do
        refute_body("wrapped json")
        assert_body('<code class="wrapped hljs nohighlight p-0 m-0">')
        assert_body('<span class="text-muted">&lt;internal:thread_sync&gt;:18:in')
        assert_body('<span class="backtrace-prefix">/mnt/software/Karafka/</span><span class="backtrace-ellipsis"></span>karafka/lib/karafka/runner.rb')
        refute_body('<span class="font-bold">')
        assert_body('<span class="text-muted">/home/mencio/.rbenv/versions/3.3.0/lib/ruby/')
        assert_body('<span class="text-muted">/home/mencio/.rbenv/versions/3.3.0/bin/bundle:25:in')
      end

      it "expect to render one frame per line" do
        assert_body(
          "&lt;internal:thread_sync&gt;:18:in `pop&#39;</span>\n" \
          '<span class="backtrace-prefix">/mnt/software/Karafka/</span><span class="backtrace-ellipsis"></span>karafka/lib/karafka/connection/conductor.rb'
        )
      end

      it "expect to collapse the paths prefix shared by the application frames by default" do
        assert_body('<div id="backtrace-paths" class="backtrace-short-paths">')
        assert_body('class="btn-action btn-toggle-backtrace-paths"')
        assert_body('data-toggle-target="backtrace-paths"')
      end
    end

    {
      "request" => "v1.2.0_quiet",
      "acceptance" => "v1.2.0_trace_result",
      "result" => "v1.2.0_trace_result"
    }.each do |type, fixture|
      context "when visiting #{type} with html in the command name" do
        before do
          topics_config.consumers.commands.name = commands_topic
          data = Fixtures.consumers_commands_json("consumers/#{fixture}", symbolize_names: false)
          data["type"] = type
          data["command"]["name"] = "<b>name</b>"
          produce(commands_topic, data.to_json)
          get "consumers/commands/0"
        end

        it "expect to render the name escaped" do
          assert_ok
          assert_body("<td>#{type}</td>")
          assert_body("<td>&lt;b&gt;name&lt;/b&gt;</td>")
          refute_body("<b>name</b>")
        end
      end
    end

    [
      "unknown",
      "../details/request",
      "",
      nil
    ].each do |type|
      context "when visiting a command with #{type.inspect} type" do
        before do
          topics_config.consumers.commands.name = commands_topic
          data = Fixtures.consumers_commands_json(
            "consumers/v1.2.0_trace_result", symbolize_names: false
          )
          data["type"] = type
          produce(commands_topic, data.to_json)
          get "consumers/commands/0"
        end

        it do
          assert_ok
          assert_body(breadcrumbs)
          refute_body("<td>Type</td>")
          refute_body('<code class="json"')
          assert_body(incompatible_message)
        end
      end
    end

    context "when visiting a tombstone message" do
      before do
        topics_config.consumers.commands.name = commands_topic
        produce(commands_topic, nil)
        get "consumers/commands/0"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        refute_body("<td>Type</td>")
        refute_body('<code class="json"')
        assert_body(incompatible_message)
      end
    end

    [
      ["an invalid JSON payload", "{invalid json", {}],
      ["a corrupt zlib payload", "this is not zlib compressed", { "zlib" => "true" }]
    ].each do |name, payload, headers|
      context "when visiting #{name}" do
        before do
          topics_config.consumers.commands.name = commands_topic
          produce(commands_topic, payload, headers: headers)
          get "consumers/commands/0"
        end

        it do
          assert_ok
          assert_body(breadcrumbs)
          refute_body("<td>Type</td>")
          refute_body('<code class="json"')
          assert_body(incompatible_message)
        end
      end
    end

    [
      [1],
      "string",
      1,
      1.5,
      true
    ].each do |payload|
      context "when visiting a #{payload.class} json payload" do
        before do
          topics_config.consumers.commands.name = commands_topic
          produce(commands_topic, payload.to_json)
          get "consumers/commands/0"
        end

        it do
          assert_ok
          assert_body(breadcrumbs)
          refute_body("<td>Type</td>")
          refute_body('<code class="json"')
          assert_body(incompatible_message)
        end
      end
    end

    [
      "command",
      "dispatched_at"
    ].each do |missing|
      context "when visiting a request missing the #{missing} key" do
        before do
          topics_config.consumers.commands.name = commands_topic
          data = Fixtures.consumers_commands_json("consumers/current")
          data.delete(missing.to_sym)
          produce(commands_topic, data.to_json)
          get "consumers/commands/0"
        end

        it do
          assert_ok
          assert_body(breadcrumbs)
          refute_body("<td>Type</td>")
          refute_body('<code class="json"')
          assert_body(incompatible_message)
        end
      end
    end

    [
      "command",
      "dispatched_at",
      "process",
      "result"
    ].each do |missing|
      context "when visiting a trace result missing the #{missing} key" do
        before do
          topics_config.consumers.commands.name = commands_topic
          data = Fixtures.consumers_commands_json("consumers/v1.2.0_trace_result")
          data.delete(missing.to_sym)
          produce(commands_topic, data.to_json)
          get "consumers/commands/0"
        end

        it do
          assert_ok
          assert_body(breadcrumbs)
          refute_body("<td>Type</td>")
          refute_body('<code class="json"')
          assert_body(incompatible_message)
        end
      end
    end

    context "when visiting a trace result whose process has no id" do
      before do
        topics_config.consumers.commands.name = commands_topic
        data = Fixtures.consumers_commands_json("consumers/v1.2.0_trace_result")
        data[:process] = {}
        produce(commands_topic, data.to_json)
        get "consumers/commands/0"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        refute_body("<td>Type</td>")
        refute_body('<code class="json"')
        assert_body(incompatible_message)
      end
    end

    context "when visiting a request with string matchers" do
      before do
        topics_config.consumers.commands.name = commands_topic
        data = Fixtures.consumers_commands_json("consumers/v1.2.0_quiet")
        data[:matchers] = "x"
        produce(commands_topic, data.to_json)
        get "consumers/commands/0"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        refute_body("<td>Type</td>")
        refute_body('<code class="json"')
        assert_body(incompatible_message)
      end
    end

    context "when visiting a trace result whose result is not a hash of hashes" do
      before do
        topics_config.consumers.commands.name = commands_topic
        data = Fixtures.consumers_commands_json("consumers/v1.2.0_trace_result")
        data[:result] = { "thread" => "not-a-hash" }
        produce(commands_topic, data.to_json)
        get "consumers/commands/0"
      end

      it do
        assert_ok
        assert_body(incompatible_message)
      end
    end

    context "when visiting a trace result with a non-hash value next to a valid one" do
      before do
        topics_config.consumers.commands.name = commands_topic
        data = Fixtures.consumers_commands_json("consumers/v1.2.0_trace_result")
        data[:result] = { "a" => { backtrace: "f" }, "b" => "x" }
        produce(commands_topic, data.to_json)
        get "consumers/commands/0"
      end

      it do
        assert_ok
        assert_body(incompatible_message)
      end
    end

    context "when visiting trace result that is not with a compatible schema" do
      before do
        topics_config.consumers.commands.name = commands_topic
        data = Fixtures.consumers_commands_json("consumers/v1.1.0_trace_result")
        data[:schema_version] = "0.0.1"
        produce(commands_topic, data.to_json)
        get "consumers/commands/0"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        refute_body(pagination)
        assert_body(incompatible_message)
      end
    end
  end

  describe "#recent" do
    context "when commands topic does not exist" do
      before do
        topics_config.consumers.commands.name = generate_topic_name

        get "consumers/commands/recent"
      end

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end

    context "when no messages are present" do
      before do
        topics_config.consumers.commands.name = commands_topic
        get "consumers/commands/recent"
      end

      it do
        assert_equal(302, response.status)
        assert_equal("/commands", response.location)
      end
    end

    context "when message exists" do
      before { get "consumers/commands/recent" }

      it do
        assert_ok
        assert_body(breadcrumbs)
        refute_body(pagination)
        assert_body("<td>Type</td>")
        assert_body('<code class="json"')
        assert_body("<td>consumers.")
      end
    end

    [
      ["an invalid JSON payload", "{invalid json", {}],
      ["a corrupt zlib payload", "this is not zlib compressed", { "zlib" => "true" }]
    ].each do |name, payload, headers|
      context "when the most recent message is #{name}" do
        before do
          topics_config.consumers.commands.name = commands_topic
          produce(commands_topic, payload, headers: headers)

          get "consumers/commands/recent"
        end

        it do
          assert_ok
          assert_body(breadcrumbs)
          assert_body("Incompatible Command Schema")
        end
      end
    end
  end
end
