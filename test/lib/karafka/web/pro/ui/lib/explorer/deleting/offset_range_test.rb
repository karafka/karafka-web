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
  let(:topic_name) { create_topic }
  let(:range) { described_class.new(topic_name, 0, offset) }
  let(:offset) { 6 }

  before do
    produce_many(topic_name, Array.new(10, &:to_s))
    Karafka::Admin.delete_records(topic_name => [{ partition: 0, offset: 2 }])
  end

  it "counts the offsets from the low watermark up to the offset" do
    assert_equal(2, range.low)
    assert_equal(10, range.high)
    assert_equal(4, range.count)
    refute(range.past_end?)
  end

  context "when the offset is below the low watermark" do
    let(:offset) { 1 }

    it { assert_equal(0, range.count) }
  end

  context "when the offset is the high watermark" do
    let(:offset) { 10 }

    it { refute(range.past_end?) }
  end

  context "when the offset is past the high watermark" do
    let(:offset) { 11 }

    it { assert(range.past_end?) }
  end
end
