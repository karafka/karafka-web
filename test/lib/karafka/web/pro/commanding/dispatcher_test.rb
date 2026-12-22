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
  before { Karafka::Web.config.topics.consumers.commands.name = commands_topic }

  let(:commands_topic) { generate_topic_name }

  describe ".request" do
    let(:command_name) { "quiet" }
    let(:acked_producer) { stub }

    before { Karafka::Web.producers.stubs(:acked).returns(acked_producer) }

    context "without matchers" do
      it "dispatches a request message with acks, without key (filtering via matchers)" do
        acked_producer.expects(:produce_async).with(has_entries(topic: commands_topic, partition: 0))
        described_class.request(command_name)
      end
    end

    context "with process_id in matchers" do
      let(:process_id) { "process123" }

      it "dispatches request with matchers for filtering" do
        acked_producer.expects(:produce_async).with(has_entries(topic: commands_topic, partition: 0))
        described_class.request(command_name, {}, matchers: { process_id: process_id })
      end
    end
  end

  describe ".result" do
    let(:process_id) { "process123" }
    let(:command_name) { "pause" }
    let(:result) { { success: true } }

    it "dispatches a result message with the correct structure" do
      Karafka::Web.producers.acked.expects(:produce_async).with(has_entries(topic: commands_topic, key: process_id, partition: 0))
      described_class.result(command_name, process_id, result)
    end
  end

  context "when the same process replied before it sends a request" do
    before do
      Karafka::Web.config.topics.consumers.commands.name = create_topic
      described_class.result("consumers.quiet", "process123", {}).wait
    end

    it "expect Kafka to confirm the request with its offset" do
      assert_equal(1, described_class.request("consumers.quiet").wait.offset)
    end
  end

  describe "TYPES" do
    let(:messages) { [] }
    let(:acked_producer) { stub }

    before do
      Karafka::Web.producers.stubs(:acked).returns(acked_producer)

      acked_producer.stubs(:produce_async).with { |message| messages << message }

      described_class.request("quiet")
      described_class.acceptance("pause", "process123")
      described_class.result("pause", "process123", {})
    end

    it "lists the payload type of every dispatched message" do
      types = messages.map { |message| JSON.parse(Zlib::Inflate.inflate(message[:payload]))["type"] }

      assert_equal(described_class::TYPES, types)
    end

    it "lists the type header of every dispatched message" do
      assert_equal(described_class::TYPES, messages.map { |message| message[:headers]["type"] })
    end

    it "lists the zlib and type headers of every dispatched message" do
      expected_headers = described_class::TYPES.map { |type| { "zlib" => "true", "type" => type } }

      assert_equal(expected_headers, messages.map { |message| message[:headers] })
    end
  end
end
