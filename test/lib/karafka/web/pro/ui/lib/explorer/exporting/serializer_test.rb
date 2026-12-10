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
  let(:result) { described_class.call(payload) }

  describe "#call" do
    context "when the payload is a Time" do
      let(:payload) { Time.at(1_234_567_890).utc }

      it "converts it to ISO 8601 with milliseconds" do
        assert_equal("2009-02-13T23:31:30.000Z", result)
      end
    end

    context "when the payload is a DateTime" do
      let(:payload) { DateTime.new(2009, 2, 13, 23, 31, 30) }

      it "converts it to ISO 8601 with milliseconds" do
        assert_equal("2009-02-13T23:31:30.000+00:00", result)
      end
    end

    context "when the payload holds a Time under a hash key" do
      let(:payload) { { at: Time.at(0).utc } }

      it "converts the nested value" do
        assert_equal({ at: "1970-01-01T00:00:00.000Z" }, result)
      end
    end

    context "when the payload holds a Time inside an array" do
      let(:payload) { [Time.at(0).utc] }

      it "converts the nested value" do
        assert_equal(["1970-01-01T00:00:00.000Z"], result)
      end
    end

    context "when an array holds a value to convert after unchanged elements" do
      let(:payload) { [1, Time.at(0).utc, "x"] }

      it "keeps the unchanged elements and converts only the target" do
        assert_equal([1, "1970-01-01T00:00:00.000Z", "x"], result)
      end
    end

    context "when the payload holds a Time in a nested hash and array" do
      let(:payload) { { rows: [{ at: Time.at(0).utc }] } }

      it "converts the deeply nested value" do
        assert_equal({ rows: [{ at: "1970-01-01T00:00:00.000Z" }] }, result)
      end
    end

    context "when the payload holds NaN" do
      let(:payload) { { value: Float::NAN } }

      it "maps it to nil" do
        assert_equal({ value: nil }, result)
      end
    end

    context "when the payload holds Infinity and -Infinity" do
      let(:payload) { [Float::INFINITY, -Float::INFINITY] }

      it "maps both to nil" do
        assert_equal([nil, nil], result)
      end
    end

    context "when the payload is cyclic" do
      let(:payload) do
        hash = {}
        hash["self"] = hash
        hash
      end

      it "stops at the nesting limit instead of raising, so JSON generation reports it" do
        assert_same(payload, result)
        assert_raises(::JSON::NestingError) { ::JSON.generate(result) }
      end
    end

    context "when the payload is a cyclic array" do
      let(:payload) do
        array = []
        array << array
        array
      end

      it "stops at the nesting limit instead of raising, so JSON generation reports it" do
        assert_same(payload, result)
        assert_raises(::JSON::NestingError) { ::JSON.generate(result) }
      end
    end

    context "when the payload holds only JSON-native values" do
      let(:payload) { { a: 1, b: 2.5, c: "x", d: true, e: nil, f: [1, 2] } }

      it "returns the same object without copying" do
        assert_same(payload, result)
      end
    end

    context "when only a nested branch holds a value to convert" do
      let(:sibling) { { untouched: true } }
      let(:payload) { { keep: sibling, deep: { at: Time.at(0).utc } } }

      it "copies only the branches on the path to the converted value" do
        expected = { keep: sibling, deep: { at: "1970-01-01T00:00:00.000Z" } }

        assert_equal(expected, result)
        refute_same(payload, result)
        assert_same(sibling, result[:keep])
      end
    end

    context "when a finite float is present" do
      let(:payload) { { value: 1.5 } }

      it "keeps it unchanged" do
        assert_same(payload, result)
      end
    end
  end
end
