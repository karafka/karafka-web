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
  let(:matcher) { described_class.new }

  let(:process_id) { "1234" }
  let(:schema_version) { "1.2.0" }
  let(:msg) do
    stub(key: message_key,
      payload: message_payload,
      headers: { "type" => message_payload[:type] })
  end

  before do
    Karafka::Web.config.tracking.consumers.sampler.stubs(:process_id).returns(process_id)

    stub_const("Karafka::Web::Pro::Commanding::Dispatcher::SCHEMA_VERSION", schema_version)
  end

  context "when message is a command of current schema version without process_id filter" do
    let(:message_key) { nil }
    let(:message_payload) { { type: "request", schema_version: schema_version } }

    it { assert(matcher.matches?(msg)) }
  end

  context "when process_id in matchers matches current process" do
    let(:message_key) { nil }
    let(:message_payload) do
      { type: "request", schema_version: schema_version, matchers: { process_id: process_id } }
    end

    it { assert(matcher.matches?(msg)) }
  end

  context "when process_id in matchers does not match current process" do
    let(:message_key) { nil }
    let(:message_payload) do
      {
        type: "request",
        schema_version: schema_version,
        matchers: { process_id: "other_process_id" }
      }
    end

    it { refute(matcher.matches?(msg)) }
  end

  context "when message type is not command" do
    let(:message_key) { nil }
    let(:message_payload) { { type: "result", schema_version: schema_version } }

    it { refute(matcher.matches?(msg)) }
  end

  context "when message schema version does not match" do
    let(:message_key) { nil }
    let(:message_payload) { { type: "request", schema_version: "2.0" } }

    it { refute(matcher.matches?(msg)) }
  end

  context "when matchers is an empty array" do
    let(:message_key) { nil }
    let(:message_payload) do
      { type: "request", schema_version: schema_version, matchers: [] }
    end

    it { refute(matcher.matches?(msg)) }
  end

  context "when matchers is a non-empty array" do
    let(:message_key) { nil }
    let(:message_payload) do
      { type: "request", schema_version: schema_version, matchers: [process_id] }
    end

    it { refute(matcher.matches?(msg)) }
  end

  context "when matchers is a string" do
    let(:message_key) { nil }
    let(:message_payload) do
      { type: "request", schema_version: schema_version, matchers: process_id }
    end

    it { refute(matcher.matches?(msg)) }
  end

  context "when matchers is false" do
    let(:message_key) { nil }
    let(:message_payload) do
      { type: "request", schema_version: schema_version, matchers: false }
    end

    it { refute(matcher.matches?(msg)) }
  end

  context "when matchers is a number" do
    let(:message_key) { nil }
    let(:message_payload) do
      { type: "request", schema_version: schema_version, matchers: 1 }
    end

    it { refute(matcher.matches?(msg)) }
  end

  context "when matchers is explicitly nil" do
    let(:message_key) { nil }
    let(:message_payload) do
      { type: "request", schema_version: schema_version, matchers: nil }
    end

    it { assert(matcher.matches?(msg)) }
  end

  # A tombstone or a foreign message must be skipped on the header alone, before anything reads
  # its payload: reading it would raise (a nil payload, a payload that does not deserialize) or
  # must not happen at all
  context "when a non-request message carries a nil payload" do
    let(:msg) { stub(key: nil, payload: nil, headers: { "type" => "result" }) }

    it { refute(matcher.matches?(msg)) }
  end

  context "when a non-request message carries a payload that does not deserialize" do
    let(:msg) do
      stub(key: nil, headers: { "type" => "result" }).tap do |message|
        message.stubs(:payload).raises(JSON::ParserError, "unexpected token 'n' at line 1 column 1")
      end
    end

    it { refute(matcher.matches?(msg)) }
  end

  context "when a non-request message's payload must never be read" do
    let(:msg) { stub(key: nil, headers: { "type" => "result" }) }

    it "skips it without reading the payload" do
      msg.expects(:payload).never

      refute(matcher.matches?(msg))
    end
  end

  context "when a request message carries a nil payload, a tombstone or a JSON null" do
    let(:msg) { stub(key: nil, payload: nil, headers: { "type" => "request" }) }

    it { refute(matcher.matches?(msg)) }
  end

  context "when a request message carries a payload that does not deserialize" do
    let(:msg) do
      stub(key: nil, headers: { "type" => "request" }).tap do |message|
        message.stubs(:payload).raises(JSON::ParserError, "unexpected token 'n' at line 1 column 1")
      end
    end

    it { refute(matcher.matches?(msg)) }
  end

  context "when a request message carries an array payload" do
    let(:msg) { stub(key: nil, payload: [1, 2], headers: { "type" => "request" }) }

    it { refute(matcher.matches?(msg)) }
  end

  context "when a request message carries a string payload" do
    let(:msg) { stub(key: nil, payload: "hello", headers: { "type" => "request" }) }

    it { refute(matcher.matches?(msg)) }
  end

  context "when a request message carries a numeric payload" do
    let(:msg) { stub(key: nil, payload: 42, headers: { "type" => "request" }) }

    it { refute(matcher.matches?(msg)) }
  end

  context "when a request message carries a boolean payload" do
    let(:msg) { stub(key: nil, payload: false, headers: { "type" => "request" }) }

    it { refute(matcher.matches?(msg)) }
  end

  context "when a valid request follows a request with an unreadable payload" do
    let(:message_key) { nil }
    let(:message_payload) { { type: "request", schema_version: schema_version } }

    let(:bad_msg) do
      stub(key: nil, payload: nil, headers: { "type" => "request" })
    end

    it "still matches the valid one" do
      refute(matcher.matches?(bad_msg))
      assert(matcher.matches?(msg))
    end
  end

  describe "matchers filtering" do
    let(:message_key) { nil }

    let(:consumer_group) do
      stub(id: "my_consumer_group")
    end

    let(:topic) do
      stub(name: "my_topic", group: consumer_group)
    end

    let(:assignments) { { topic => [0, 1, 2] } }

    before do
      Karafka::App.stubs(:assignments).returns(assignments)
    end

    context "when no matchers are specified" do
      let(:message_payload) do
        { type: "request", schema_version: schema_version }
      end

      it { assert(matcher.matches?(msg)) }
    end

    context "when matchers is empty hash" do
      let(:message_payload) do
        { type: "request", schema_version: schema_version, matchers: {} }
      end

      it { assert(matcher.matches?(msg)) }
    end

    context "with consumer_group_id matcher" do
      context "when consumer_group_id matches an assignment" do
        let(:message_payload) do
          {
            type: "request",
            schema_version: schema_version,
            matchers: { consumer_group_id: "my_consumer_group" }
          }
        end

        it { assert(matcher.matches?(msg)) }
      end

      context "when consumer_group_id does not match any assignment" do
        let(:message_payload) do
          {
            type: "request",
            schema_version: schema_version,
            matchers: { consumer_group_id: "other_consumer_group" }
          }
        end

        it { refute(matcher.matches?(msg)) }
      end
    end

    context "with topic matcher" do
      context "when topic matches an assignment" do
        let(:message_payload) do
          {
            type: "request",
            schema_version: schema_version,
            matchers: { topic: "my_topic" }
          }
        end

        it { assert(matcher.matches?(msg)) }
      end

      context "when topic does not match any assignment" do
        let(:message_payload) do
          {
            type: "request",
            schema_version: schema_version,
            matchers: { topic: "other_topic" }
          }
        end

        it { refute(matcher.matches?(msg)) }
      end
    end

    context "with multiple matchers (AND logic)" do
      context "when all matchers match" do
        let(:message_payload) do
          {
            type: "request",
            schema_version: schema_version,
            matchers: {
              consumer_group_id: "my_consumer_group",
              topic: "my_topic"
            }
          }
        end

        it { assert(matcher.matches?(msg)) }
      end

      context "when one matcher fails" do
        let(:message_payload) do
          {
            type: "request",
            schema_version: schema_version,
            matchers: {
              consumer_group_id: "my_consumer_group",
              topic: "other_topic"
            }
          }
        end

        it { refute(matcher.matches?(msg)) }
      end

      context "when all matchers fail" do
        let(:message_payload) do
          {
            type: "request",
            schema_version: schema_version,
            matchers: {
              consumer_group_id: "other_consumer_group",
              topic: "other_topic"
            }
          }
        end

        it { refute(matcher.matches?(msg)) }
      end
    end

    context "with unknown matcher type" do
      let(:message_payload) do
        {
          type: "request",
          schema_version: schema_version,
          matchers: { unknown_matcher: "some_value" }
        }
      end

      it "ignores unknown matchers for forward compatibility" do
        assert(matcher.matches?(msg))
      end
    end

    context "with unknown matcher combined with known matcher" do
      context "when known matcher passes" do
        let(:message_payload) do
          {
            type: "request",
            schema_version: schema_version,
            matchers: {
              consumer_group_id: "my_consumer_group",
              unknown_matcher: "some_value"
            }
          }
        end

        it { assert(matcher.matches?(msg)) }
      end

      context "when known matcher fails" do
        let(:message_payload) do
          {
            type: "request",
            schema_version: schema_version,
            matchers: {
              consumer_group_id: "other_consumer_group",
              unknown_matcher: "some_value"
            }
          }
        end

        it { refute(matcher.matches?(msg)) }
      end
    end

    context "with consumer group, topic and partition matchers combined" do
      context "when the partition is assigned only on another topic of the consumer group" do
        let(:other_topic) do
          stub(name: "other_topic", group: consumer_group)
        end

        let(:assignments) { { topic => [0, 2], other_topic => [1] } }

        let(:message_payload) do
          {
            type: "request",
            schema_version: schema_version,
            matchers: {
              consumer_group_id: "my_consumer_group",
              topic: "my_topic",
              partition_id: 1
            }
          }
        end

        it { refute(matcher.matches?(msg)) }
      end

      context "when the topic is assigned only in another consumer group" do
        let(:other_consumer_group) do
          stub(id: "other_consumer_group")
        end

        let(:foreign_topic) do
          stub(name: "my_topic", group: other_consumer_group)
        end

        let(:other_topic) do
          stub(name: "other_topic", group: consumer_group)
        end

        let(:assignments) { { foreign_topic => [0, 1], other_topic => [0] } }

        let(:message_payload) do
          {
            type: "request",
            schema_version: schema_version,
            matchers: {
              consumer_group_id: "my_consumer_group",
              topic: "my_topic"
            }
          }
        end

        it { refute(matcher.matches?(msg)) }
      end

      context "when consumer group, topic and partition match one assignment" do
        let(:other_topic) do
          stub(name: "other_topic", group: consumer_group)
        end

        let(:assignments) { { other_topic => [0], topic => [1, 2] } }

        let(:message_payload) do
          {
            type: "request",
            schema_version: schema_version,
            matchers: {
              consumer_group_id: "my_consumer_group",
              topic: "my_topic",
              partition_id: 2
            }
          }
        end

        it { assert(matcher.matches?(msg)) }
      end
    end

    context "when no assignments exist" do
      let(:assignments) { {} }

      context "with consumer_group_id matcher" do
        let(:message_payload) do
          {
            type: "request",
            schema_version: schema_version,
            matchers: { consumer_group_id: "my_consumer_group" }
          }
        end

        it { refute(matcher.matches?(msg)) }
      end

      context "with topic matcher" do
        let(:message_payload) do
          {
            type: "request",
            schema_version: schema_version,
            matchers: { topic: "my_topic" }
          }
        end

        it { refute(matcher.matches?(msg)) }
      end
    end
  end
end
