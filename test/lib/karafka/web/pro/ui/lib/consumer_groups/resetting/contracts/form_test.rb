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
  let(:contract) { described_class.new }
  let(:result) { contract.call(params) }
  let(:params) { { topic: "", offset_type: "earliest", offset: "", timestamp: "" } }

  %w[earliest latest].each do |offset_type|
    context "when resetting to #{offset_type}" do
      before { params[:offset_type] = offset_type }

      it { assert(result.success?) }
    end
  end

  context "when the offset type is unknown" do
    before { params[:offset_type] = "middle" }

    it do
      assert_equal(
        "must be earliest, latest, timestamp or offset",
        result.errors[:offset_type]
      )
    end
  end

  context "when resetting to an offset" do
    before { params[:offset_type] = "offset" }

    %w[0 7 9223372036854775807].each do |offset|
      it "accepts #{offset}" do
        params[:offset] = offset

        assert(result.success?)
      end
    end

    ["", "abc", "-1", "5abc", "9223372036854775808"].each do |offset|
      it "rejects #{offset.inspect}" do
        params[:offset] = offset

        assert_equal(
          "needs to be an integer between 0 and 9223372036854775807",
          result.errors[:offset]
        )
      end
    end
  end

  context "when resetting to a timestamp" do
    before { params[:offset_type] = "timestamp" }

    it "accepts a timestamp in ms" do
      params[:timestamp] = "1767225780000"

      assert(result.success?)
    end

    ["", "abc", "-1", "5abc", "9223372036854775808"].each do |timestamp|
      it "rejects #{timestamp.inspect}" do
        params[:timestamp] = timestamp

        assert_equal(
          "must be a Kafka message timestamp with ms precision",
          result.errors[:timestamp]
        )
      end
    end
  end

  context "when resetting to earliest with an invalid offset" do
    before { params[:offset] = "abc" }

    it "ignores the offset" do
      assert(result.success?)
    end
  end

  context "when the topic names are supplied" do
    before { params[:topic_names] = %w[orders payments] }

    it "accepts one of them" do
      params[:topic] = "orders"

      assert(result.success?)
    end

    it "accepts all topics" do
      assert(result.success?)
    end

    it "rejects another topic" do
      params[:topic] = "other"

      assert_equal(
        "Consumer group has no committed offsets for this topic",
        result.errors[:topic]
      )
    end
  end
end
