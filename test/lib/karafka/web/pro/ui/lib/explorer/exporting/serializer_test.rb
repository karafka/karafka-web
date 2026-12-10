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

  # A payload that contains itself is where a missing memo shows up as work rather than as a
  # wrong value: without it the walk is 2^100 calls. So it runs in a thread the spec can give
  # up on, which turns that regression into a failure instead of a hung suite
  def walk(payload)
    thread = Thread.new { described_class.call(payload) }

    assert(thread.join(5), "the walk did not stop at once")

    thread.value
  end

  # @param levels [Integer] how many arrays the chain has, the innermost one included
  # @param inner [Object] what the innermost array holds
  # @return [Array] arrays nested `levels` deep
  def array_chain(levels, inner)
    (levels - 1).times.reduce(inner) { |chain, _| [chain] }
  end

  # @param levels [Integer] how many hashes the chain has, the innermost one included
  # @param inner [Hash] what the innermost hash holds
  # @return [Hash] hashes nested `levels` deep, each under `:n`
  def hash_chain(levels, inner)
    (levels - 1).times.reduce(inner) { |chain, _| { n: chain } }
  end

  # @param chain [Object] a chain built by the two above
  # @param levels [Integer] how many containers to walk down
  # @param key [Integer, Symbol] the key every container of the chain holds the next under
  # @return [Object] the container or the value at that depth
  def down(chain, levels, key)
    levels.times.reduce(chain) { |current, _| current[key] }
  end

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

    context "when the same container is reachable from two places" do
      let(:shared_hash) { { at: Time.at(0).utc } }
      let(:shared_array) { [Time.at(0).utc] }
      let(:payload) do
        {
          first_hash: shared_hash,
          second_hash: shared_hash,
          first_array: shared_array,
          second_array: shared_array
        }
      end

      it "walks each of them once and reuses the converted value" do
        # Without the identity memo each occurrence is walked on its own, so the converted
        # values are different objects. This is the fast proof that the memo is there: on a
        # payload that refers to itself the missing memo is not a wrong result but 2^100 calls
        assert_equal(
          {
            first_hash: { at: "1970-01-01T00:00:00.000Z" },
            second_hash: { at: "1970-01-01T00:00:00.000Z" },
            first_array: ["1970-01-01T00:00:00.000Z"],
            second_array: ["1970-01-01T00:00:00.000Z"]
          },
          result
        )
        assert_same(result[:first_hash], result[:second_hash])
        assert_same(result[:first_array], result[:second_array])
      end
    end

    context "when the payload is cyclic" do
      let(:payload) do
        hash = {}
        hash["a"] = hash
        hash["b"] = hash
        hash
      end

      it "stops at once instead of raising, so JSON generation reports it" do
        converted = walk(payload)

        assert_same(payload, converted)
        assert_raises(::JSON::NestingError) { ::JSON.generate(converted) }
      end
    end

    context "when the payload is a cyclic array" do
      let(:payload) do
        array = []
        array << array
        array << array
        array
      end

      it "stops at once instead of raising, so JSON generation reports it" do
        converted = walk(payload)

        assert_same(payload, converted)
        assert_raises(::JSON::NestingError) { ::JSON.generate(converted) }
      end
    end

    context "when a cyclic payload also holds a Time" do
      let(:payload) do
        hash = { "at" => Time.at(0).utc }
        hash["a"] = hash
        hash["b"] = hash
        hash
      end

      it "converts the Time and leaves the cycle itself alone" do
        # The top hash is a copy because its Time changed. The back-references are still the
        # original hash: the walk sees it is already being walked and stops there, instead of
        # copying it once per level down to the nesting limit
        converted = walk(payload)

        # Identity goes through a boolean, because `assert_same` builds its message by
        # inspecting both sides and inspecting a cyclic payload walks it
        first_is_payload = converted["a"].equal?(payload)
        second_is_payload = converted["b"].equal?(payload)

        refute_same(payload, converted)
        assert_equal("1970-01-01T00:00:00.000Z", converted["at"])
        assert(first_is_payload, "the first back-reference should be the payload")
        assert(second_is_payload, "the second back-reference should be the payload")
        assert_raises(::JSON::NestingError) { ::JSON.generate(converted) }
      end
    end

    context "when a cyclic array also holds a Time" do
      let(:payload) do
        array = [Time.at(0).utc]
        array << array
        array << array
        array
      end

      it "converts the Time and leaves the cycle itself alone" do
        converted = walk(payload)

        first_is_payload = converted[1].equal?(payload)
        second_is_payload = converted[2].equal?(payload)

        refute_same(payload, converted)
        assert_equal("1970-01-01T00:00:00.000Z", converted[0])
        assert(first_is_payload, "the first back-reference should be the payload")
        assert(second_is_payload, "the second back-reference should be the payload")
        assert_raises(::JSON::NestingError) { ::JSON.generate(converted) }
      end
    end

    context "when the payload is nested deeper than the stack can walk" do
      let(:payload) { hash_chain(20_000, { done: true }) }

      it "stops at the nesting limit instead of a SystemStackError, so JSON generation reports it" do
        assert_raises(::JSON::NestingError) { ::JSON.generate(result) }
      end
    end

    context "when the payload is an array chain nested deeper than the stack can walk" do
      let(:payload) { array_chain(20_000, [Time.at(0).utc]) }

      it "stops at the nesting limit instead of a SystemStackError, so JSON generation reports it" do
        assert_raises(::JSON::NestingError) { ::JSON.generate(result) }
      end
    end

    context "when the payload is nested to the json gem nesting limit" do
      let(:payload) { array_chain(100, [Time.at(0).utc, Float::NAN]) }

      it "converts inside the last array and the export generates" do
        # 100 levels is the most `JSON.generate` takes, so the walk has to reach the last
        # container: a limit one level too low leaves the Time and the NaN unconverted, and
        # the export of a payload that JSON itself accepts would fail
        assert_equal(
          "#{"[" * 100}\"1970-01-01T00:00:00.000Z\",null#{"]" * 100}",
          ::JSON.generate(result)
        )
      end
    end

    context "when a hash payload is nested to the json gem nesting limit" do
      let(:payload) { hash_chain(100, { at: Time.at(0).utc, value: Float::NAN }) }

      it "converts inside the last hash and the export generates" do
        assert_equal({ at: "1970-01-01T00:00:00.000Z", value: nil }, down(result, 99, :n))
        assert_equal(100, ::JSON.generate(result).count("{"))
      end
    end

    context "when the payload is nested past the json gem nesting limit" do
      let(:payload) { array_chain(101, [Time.at(0).utc]) }

      it "stops at the limit and lets JSON generation report it" do
        # The array at the limit is returned as it is. Walking past it would copy it and
        # convert inside it, and `JSON.generate` rejects that nesting either way
        assert_same(down(payload, 100, 0), down(result, 100, 0))
        assert_instance_of(::Time, down(result, 101, 0))
        assert_raises(::JSON::NestingError) { ::JSON.generate(result) }
      end
    end

    context "when a hash payload is nested past the json gem nesting limit" do
      let(:payload) { hash_chain(101, { at: Time.at(0).utc }) }

      it "stops at the limit and lets JSON generation report it" do
        assert_same(down(payload, 100, :n), down(result, 100, :n))
        assert_instance_of(::Time, down(result, 100, :n)[:at])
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
