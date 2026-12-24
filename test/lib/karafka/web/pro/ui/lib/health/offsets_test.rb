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
  let(:topic_name) { create_topic(partitions: 2) }
  let(:consumer_group_id) { SecureRandom.uuid }
  let(:offsets) { described_class.new(consumer_group_id, topic_name) }
  let(:committed) do
    Karafka::Admin
      .read_lags_with_offsets({ consumer_group_id => [topic_name] })
      .dig(consumer_group_id, topic_name)
      .transform_values { |details| details[:offset] }
  end

  before do
    produce_many(topic_name, Array.new(5, &:to_s), partition: 1)
    Karafka::Admin.seek_consumer_group(consumer_group_id, { topic_name => { 0 => 0, 1 => 2 } })
  end

  it { assert_equal(consumer_group_id, offsets.kafka_group_id) }

  it "reads the committed offset and lag of each partition" do
    assert_equal({ 0 => { offset: 0, lag: 0 }, 1 => { offset: 2, lag: 3 } }, offsets.partitions)
  end

  it "deletes the committed offsets of all the partitions" do
    offsets.delete

    assert_equal({ 0 => -1, 1 => -1 }, committed)
  end

  context "when Kafka does not list the group" do
    let(:offsets) { described_class.new(SecureRandom.uuid, topic_name) }

    it { assert_raises(Karafka::Web::Errors::Ui::NotFoundError) { offsets.kafka_group_id } }
    it { assert_raises(Karafka::Web::Errors::Ui::NotFoundError) { offsets.partitions } }
  end

  context "when the topic does not exist" do
    let(:offsets) { described_class.new(consumer_group_id, SecureRandom.uuid) }

    it { assert_raises(Karafka::Web::Errors::Ui::NotFoundError) { offsets.partitions } }
  end

  context "when the group has no offsets on the topic" do
    let(:offsets) { described_class.new(consumer_group_id, create_topic) }

    it { assert_equal({ 0 => { offset: -1, lag: -1 } }, offsets.partitions) }
  end
end
