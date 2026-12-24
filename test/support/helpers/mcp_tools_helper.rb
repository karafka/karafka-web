# frozen_string_literal: true

# Shared setup of the MCP tools tests: a server with an audit log, JSON-RPC calls to it and the
# records of its audit topic. Each test sets `arguments` and points the audit topic at
# `audit_topic` in its `before`
module McpToolsHelper
  # Topics of `#shared_topic` by spec file and role
  SHARED_TOPICS = {}

  private_constant :SHARED_TOPICS

  class << self
    # @param base [Class] spec class including the helper
    def included(base)
      base.class_eval do
        let(:server) { Karafka::Web::Pro::Mcp::Server.new(Karafka::Web::Pro::Mcp::Audit.new({})) }
        let(:audit_topic) { shared_topic(:audit) }
        let(:payload) { rpc("tools/call", { name: described_class.name, arguments: arguments }) }
        let(:result) { payload.fetch("result") }
        let(:rpc_error) { payload.fetch("error") }
        # Data of a tool result, sent as JSON in its text
        let(:data) { JSON.parse(result.dig("content", 0, "text")) }
        # Message of a tool result marked as an error, nil when it is not one
        let(:tool_error) { result.dig("content", 0, "text") if result["isError"] }
        let(:listed) { rpc("tools/list").dig("result", "tools").map { |tool| tool["name"] } }
        let(:failing) { stub }
        # Rejections and read-only tool results are written with `produce_async`, so they can
        # reach the topic after the call returns
        let(:records) do
          wait_for_messages(audit_topic)

          messages_since_start(audit_topic).map { |message| JSON.parse(message.raw_payload) }
        end
      end
    end
  end

  # @param rpc_method [String] JSON-RPC method
  # @param params [Hash, nil] JSON-RPC params
  # @return [Hash] parsed JSON-RPC response
  def rpc(rpc_method, params = nil)
    request = { jsonrpc: "2.0", id: 1, method: rpc_method }
    request[:params] = params if params

    JSON.parse(server.call(request.to_json)[2].join)
  end

  # Creating a topic takes most of a test's time, so the tests of one file share their topics.
  # Each test reads only the messages that come after the offset the topic had when that test
  # first used it.
  #
  # @param name [Symbol] role of the topic in the tests of this file
  # @return [String] topic name
  def shared_topic(name)
    file_spec = self.class
    file_spec = file_spec.superclass while file_spec.superclass < Minitest::Spec

    topic = (SHARED_TOPICS[[file_spec, name]] ||= create_topic)

    @start_offsets ||= {}
    @start_offsets[topic] ||= begin
      # Records of the previous test sent with `produce_async` must not land after this offset
      Karafka::Web.producer.flush_sync
      Karafka::Admin.read_watermark_offsets(topic, 0).last
    end

    topic
  end

  # @param topic [String] topic from `#shared_topic`
  # @param count [Integer] max messages to read
  # @return [Array<Karafka::Messages::Message>] messages this test produced to the topic
  def messages_since_start(topic, count = 100)
    Karafka::Admin.read_topic(topic, 0, count, @start_offsets.fetch(topic))
  end

  # Waits until the first message this test produced to the topic is readable
  #
  # @param topic [String] topic from `#shared_topic`
  def wait_for_messages(topic)
    wait_for_offset_visible(topic, 0, @start_offsets.fetch(topic))
  end
end
