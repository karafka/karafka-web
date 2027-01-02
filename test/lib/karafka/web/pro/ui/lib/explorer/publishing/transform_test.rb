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
  # Baseline normalized data; individual tests override via merge
  def data(**overrides)
    {
      payload: "",
      payload_file: nil,
      tombstone: false,
      key: "",
      partition: "",
      headers: ""
    }.merge(overrides)
  end

  describe ".call" do
    it "builds a minimal message with just topic and payload" do
      message = described_class.call("t", data(payload: "hello"))

      assert_equal({ topic: "t", payload: "hello" }, message)
    end

    it "includes key, partition and headers when present" do
      message = described_class.call(
        "t",
        data(payload: "x", key: "k", partition: "3", headers: "h: v")
      )

      assert_equal("t", message[:topic])
      assert_equal("x", message[:payload])
      assert_equal("k", message[:key])
      assert_equal(3, message[:partition])
      assert_equal({ "h" => "v" }, message[:headers])
    end

    it "omits key/partition/headers when blank" do
      message = described_class.call("t", data(payload: "x"))

      refute(message.key?(:key))
      refute(message.key?(:partition))
      refute(message.key?(:headers))
    end

    it "prefers the uploaded file over the textarea payload" do
      message = described_class.call("t", data(payload: "from-text", payload_file: "from-file"))

      assert_equal("from-file", message[:payload])
    end

    it "builds a null payload for a tombstone" do
      message = described_class.call("t", data(payload: "ignored", tombstone: true))

      assert_nil(message[:payload])
    end
  end

  describe ".payload" do
    it "returns the textarea bytes untouched" do
      assert_equal("  raw bytes  ", described_class.payload(data(payload: "  raw bytes  ")))
    end

    it "prefers the uploaded file bytes" do
      content = "binary\x00".b

      assert_equal(content, described_class.payload(data(payload: "text", payload_file: content)))
    end

    it "is nil for a tombstone, ignoring the payload and file" do
      assert_nil(
        described_class.payload(data(payload: "text", payload_file: "file", tombstone: true))
      )
    end

    it "falls back to the textarea when the uploaded file is empty" do
      assert_equal("text", described_class.payload(data(payload: "text", payload_file: "")))
    end
  end

  describe ".headers" do
    it "parses key: value lines and skips blank ones" do
      assert_equal(
        { "a" => "b", "c" => "d" },
        described_class.headers("a: b\n\nc: d\n")
      )
    end

    it "skips lines with an empty key" do
      assert_equal({ "a" => "b" }, described_class.headers(": nokey\na: b"))
    end

    it "skips lines without a colon" do
      assert_equal({ "a" => "b" }, described_class.headers("no-colon\na: b"))
    end

    it "keeps a value holding invalid UTF-8 bytes and a colon verbatim" do
      headers = described_class.headers((+"a: b\xFF:c").force_encoding(Encoding::UTF_8))

      assert_equal(["a"], headers.keys)
      assert_equal("b\xFF:c".b.bytes, headers["a"].b.bytes)
    end
  end

  describe ".headers?" do
    it { assert(described_class.headers?("a: b\nc: d")) }
    it { assert(described_class.headers?("a: b\n\n")) }
    it { refute(described_class.headers?("a: b\nno-colon")) }
    it { refute(described_class.headers?(": no-key")) }

    it "accepts a line whose value holds invalid UTF-8 bytes" do
      assert(described_class.headers?((+"a: b\xFF").force_encoding("UTF-8")))
    end

    it "rejects a malformed line holding invalid UTF-8 bytes without raising" do
      refute(described_class.headers?((+"a\xFFb no-colon").force_encoding("UTF-8")))
    end
  end
end
