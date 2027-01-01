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
  let(:topic) { create_topic(partitions: 2) }
  let(:group_id) { SecureRandom.uuid }
  let(:partitions) do
    [
      { topic_name: topic, id: 0, lag: 5, stored_offset: 5 },
      { topic_name: topic, id: 1, lag: 5, stored_offset: 5 }
    ]
  end

  def new_offsets(position, value = nil)
    described_class.new(group_id, partitions, position, value).partitions.map { |p| p[:new_offset] }
  end

  before do
    produce_many(topic, Array.new(10) { |i| i.to_s }, partition: 0)
    produce_many(topic, Array.new(10) { |i| i.to_s }, partition: 1)
    Karafka::Admin.delete_records({ topic => [{ partition: 0, offset: 2 }] })
  end

  it "resolves earliest to the low watermarks" do
    assert_equal([2, 0], new_offsets("earliest"))
  end

  it "resolves latest to the high watermarks" do
    assert_equal([10, 10], new_offsets("latest"))
  end

  it "keeps a given offset" do
    assert_equal([7, 7], new_offsets("offset", 7))
  end

  it "resolves a timestamp before the first message to the low watermarks" do
    assert_equal([2, 0], new_offsets("timestamp", 946_684_800_000))
  end

  it "resolves a timestamp after the last message to the high watermarks" do
    assert_equal([10, 10], new_offsets("timestamp", 4_102_444_800_000))
  end

  it "keeps the committed offsets in the plan" do
    plan = described_class.new(group_id, partitions, "latest", nil)

    assert_equal([5, 5], plan.partitions.map { |p| p[:stored_offset] })
  end

  describe "#apply" do
    it "moves the committed offsets to the position" do
      described_class.new(group_id, partitions, "earliest", nil).apply

      assert_equal(
        { topic => { 0 => 2, 1 => 0 } },
        Karafka::Admin.read_committed_offsets(group_id).fetch(group_id)
      )
    end
  end
end
