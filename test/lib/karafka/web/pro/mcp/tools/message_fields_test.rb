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
  let(:serializer) do
    mod = described_class

    Class.new do
      include mod

      def call(message, fields)
        message_fields(message, fields)
      end
    end.new
  end

  let(:headers) { { "source" => "app" } }
  let(:payload) { { "id" => 1 } }
  let(:kafka_message) do
    stub(key: "user-1", headers: headers, payload: payload, raw_payload: "raw-bytes")
  end
  let(:result) { serializer.call(kafka_message, %i[key headers payload]) }

  it "serializes the fields" do
    assert_equal("user-1", result[:key])
    assert_equal({ "source" => "app" }, result[:headers])
    assert_equal({ "id" => 1 }, result[:payload])
    assert_empty(result.values_at(:filtered_fields, :raw_fields, :failed_fields, :truncated_fields).flatten)
  end

  context "when the messages policy hides the payload" do
    let(:headers) { { "encryption" => "1" } }

    it "leaves it out and lists it as filtered" do
      assert_nil(result[:payload])
      assert_equal(["payload"], result[:filtered_fields])
    end
  end

  context "when the payload cannot be deserialized" do
    before { kafka_message.stubs(:payload).raises(StandardError) }

    it "uses the raw payload and lists it as raw" do
      assert_equal("raw-bytes", result[:payload])
      assert_equal(["payload"], result[:raw_fields])
    end
  end

  context "when the payload cannot be converted to JSON" do
    let(:payload) do
      Object.new.tap { |object| object.define_singleton_method(:to_json) { |*| raise StandardError } }
    end

    it "leaves it out and lists it as failed" do
      assert_nil(result[:payload])
      assert_equal(["payload"], result[:failed_fields])
    end
  end

  context "when the payload holds a time and a non-finite float" do
    let(:payload) { { "at" => Time.at(1, 123, :millisecond).utc, "ratio" => Float::NAN } }

    it "converts the time to ISO 8601 with milliseconds and the float to nil" do
      assert_equal({ "at" => "1970-01-01T00:00:01.123Z", "ratio" => nil }, result[:payload])
      assert_empty(result[:failed_fields])
    end
  end

  context "when the payload JSON is longer than the limit" do
    let(:payload) { "a" * 20_000 }

    it "cuts it and lists it as truncated" do
      assert_equal(10_240, result[:payload].bytesize)
      assert_equal(["payload"], result[:truncated_fields])
    end
  end

  context "when the payload holds bytes that are not valid UTF-8" do
    let(:payload) { "ok\xFF".b }

    it { assert_equal("ok\uFFFD", result[:payload]) }
  end
end
