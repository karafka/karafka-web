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
  let(:matcher) { described_class.new(msg) }

  let(:msg) { stub(payload: payload_value) }

  describe "#matches?" do
    context "when payload is a hash" do
      let(:payload_value) { { schema_version: "1.2.0", type: "request" } }

      it { assert(matcher.matches?) }
    end

    context "when payload is an empty hash" do
      let(:payload_value) { {} }

      it { assert(matcher.matches?) }
    end

    context "when payload is nil, a tombstone or a JSON null" do
      let(:payload_value) { nil }

      it { refute(matcher.matches?) }
    end

    context "when payload is an empty array" do
      let(:payload_value) { [] }

      it { refute(matcher.matches?) }
    end

    context "when payload is a non-empty array" do
      let(:payload_value) { [1, 2] }

      it { refute(matcher.matches?) }
    end

    context "when payload is a string" do
      let(:payload_value) { "hello" }

      it { refute(matcher.matches?) }
    end

    context "when payload is a number" do
      let(:payload_value) { 42 }

      it { refute(matcher.matches?) }
    end

    context "when payload is a float" do
      let(:payload_value) { 4.2 }

      it { refute(matcher.matches?) }
    end

    context "when payload is true" do
      let(:payload_value) { true }

      it { refute(matcher.matches?) }
    end

    context "when payload is false" do
      let(:payload_value) { false }

      it { refute(matcher.matches?) }
    end

    context "when the payload does not deserialize" do
      let(:msg) { stub }

      before { msg.stubs(:payload).raises(JSON::ParserError, "unexpected token") }

      it { refute(matcher.matches?) }
    end

    # Empty and truncated zlib bodies raise this through the routed deserializer. The read is
    # stubbed because those bodies warn about an unfinished zstream and warnings fail the suite
    context "when the payload does not decompress" do
      let(:msg) { stub }

      before { msg.stubs(:payload).raises(Zlib::BufError, "buffer error") }

      it { refute(matcher.matches?) }
    end

    context "when the payload read raises an unrelated error" do
      let(:msg) { stub }

      before { msg.stubs(:payload).raises(RuntimeError, "boom") }

      it "lets it propagate so it is reported and the listener backs off" do
        assert_raises(RuntimeError) { matcher.matches? }
      end
    end

    # The routed commands deserializer inflates bodies carrying a zlib header before parsing
    # and a corrupt stream raises Zlib::Error there. The body is corrupted by flipping a byte,
    # never by truncating: a truncated stream warns about an unfinished zstream and any
    # warning fails the suite
    context "with the real Web deserializer and a zlib header" do
      let(:compressed) { Zlib::Deflate.deflate('{"schema_version": "1.2.0"}') }

      let(:msg) do
        Karafka::Messages::Message.new(
          raw_payload,
          Karafka::Messages::Metadata.new(
            deserializers: stub(
              payload: Karafka::Web::Serialization::Deserializer.new,
              headers: ->(metadata) { metadata.raw_headers }
            ),
            raw_headers: { "zlib" => "true" },
            topic: "commands",
            partition: 0,
            offset: 0
          )
        )
      end

      context "when the body is plain JSON, not compressed" do
        let(:raw_payload) { '{"schema_version": "1.2.0"}' }

        it { refute(matcher.matches?) }
      end

      context "when the body is a compressed stream with a corrupted byte" do
        let(:raw_payload) do
          compressed.tap { |body| body[5] = ((body[5].ord + 1) % 256).chr }
        end

        it { refute(matcher.matches?) }
      end

      context "when the body inflates into a hash" do
        let(:raw_payload) { compressed }

        it { assert(matcher.matches?) }
      end
    end
  end
end
