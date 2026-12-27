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

  let(:msg) do
    stub(payload: { matchers: matchers })
  end

  let(:matchers) { {} }

  let(:consumer_group) do
    stub(id: "my_consumer_group")
  end

  let(:topic) do
    stub(name: "my_topic", group: consumer_group)
  end

  let(:assignments) { { topic => [0, 1, 2] } }

  before do
    Karafka::App.stubs(:assignments).returns(assignments)
  end

  describe "#apply?" do
    context "when matchers are empty" do
      let(:matchers) { {} }

      it { refute(matcher.apply?) }
    end

    context "when the message has no matchers" do
      let(:msg) { stub(payload: {}) }

      it { refute(matcher.apply?) }
    end

    context "when only process_id is specified" do
      let(:matchers) { { process_id: "x" } }

      it { refute(matcher.apply?) }
    end

    context "when consumer_group_id is specified" do
      let(:matchers) { { consumer_group_id: "my_consumer_group" } }

      it { assert(matcher.apply?) }
    end

    context "when topic is specified" do
      let(:matchers) { { topic: "my_topic" } }

      it { assert(matcher.apply?) }
    end

    context "when partition_id is specified" do
      let(:matchers) { { partition_id: 0 } }

      it { assert(matcher.apply?) }
    end
  end

  describe "#matches?" do
    context "when only consumer_group_id matches" do
      let(:matchers) { { consumer_group_id: "my_consumer_group" } }

      it { assert(matcher.matches?) }
    end

    context "when consumer_group_id does not match" do
      let(:matchers) { { consumer_group_id: "other_consumer_group" } }

      it { refute(matcher.matches?) }
    end

    context "when only topic matches" do
      let(:matchers) { { topic: "my_topic" } }

      it { assert(matcher.matches?) }
    end

    context "when topic does not match" do
      let(:matchers) { { topic: "other_topic" } }

      it { refute(matcher.matches?) }
    end

    context "when only partition_id matches" do
      let(:matchers) { { partition_id: 1 } }

      it { assert(matcher.matches?) }
    end

    context "when partition_id does not match" do
      let(:matchers) { { partition_id: 99 } }

      it { refute(matcher.matches?) }
    end

    context "when all criteria match one assignment" do
      let(:matchers) do
        { consumer_group_id: "my_consumer_group", topic: "my_topic", partition_id: 2 }
      end

      it { assert(matcher.matches?) }
    end

    context "when the partition is assigned only on another topic of the consumer group" do
      let(:other_topic) do
        stub(name: "other_topic", group: consumer_group)
      end

      let(:assignments) { { topic => [0, 2], other_topic => [1] } }

      let(:matchers) do
        { consumer_group_id: "my_consumer_group", topic: "my_topic", partition_id: 1 }
      end

      it { refute(matcher.matches?) }
    end

    context "when the topic is assigned only in another consumer group" do
      let(:other_consumer_group) do
        stub(id: "other_consumer_group")
      end

      let(:foreign_topic) do
        stub(name: "my_topic", group: other_consumer_group)
      end

      let(:other_topic) do
        stub(name: "other_topic", group: consumer_group)
      end

      let(:assignments) { { foreign_topic => [0, 1], other_topic => [0] } }

      let(:matchers) { { consumer_group_id: "my_consumer_group", topic: "my_topic" } }

      it { refute(matcher.matches?) }
    end

    context "when topic and partition match the same assignment without a consumer group" do
      let(:matchers) { { topic: "my_topic", partition_id: 1 } }

      it { assert(matcher.matches?) }
    end

    context "when topic matches but the partition is assigned only on another topic" do
      let(:other_topic) do
        stub(name: "other_topic", group: consumer_group)
      end

      let(:assignments) { { topic => [0], other_topic => [1] } }

      let(:matchers) { { topic: "my_topic", partition_id: 1 } }

      it { refute(matcher.matches?) }
    end

    context "when the same topic name is assigned in two consumer groups" do
      let(:other_consumer_group) do
        stub(id: "other_consumer_group")
      end

      let(:foreign_topic) do
        stub(name: "my_topic", group: other_consumer_group)
      end

      let(:assignments) { { foreign_topic => [0], topic => [1] } }

      let(:matchers) { { consumer_group_id: "my_consumer_group", topic: "my_topic" } }

      it { assert(matcher.matches?) }
    end

    context "when there are no assignments" do
      let(:assignments) { {} }
      let(:matchers) { { consumer_group_id: "my_consumer_group" } }

      it { refute(matcher.matches?) }
    end
  end
end
