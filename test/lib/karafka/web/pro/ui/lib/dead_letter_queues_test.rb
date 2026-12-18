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
  let(:routed_dlq_topic) { create_topic }
  let(:pattern_dlq_topic) { create_topic(topic_name: "#{generate_topic_name}-dlq") }
  let(:other_topic) { create_topic }
  let(:ui) { Karafka::Web.config.ui }
  let(:original_patterns) { ui.dead_letter_queue_patterns }

  before do
    original_patterns
    ui.dead_letter_queue_patterns = [/(dlq)|(dead_letter)/i]

    dlq_topic = routed_dlq_topic
    source_topic = other_topic
    pattern_dlq_topic

    draw_routes do
      topic source_topic do
        consumer Karafka::BaseConsumer
        dead_letter_queue(topic: dlq_topic, max_retries: 0)
      end
    end
  end

  after { ui.dead_letter_queue_patterns = original_patterns }

  describe "#topics" do
    let(:names) { described_class.topics.map { |topic| topic[:topic_name] } }

    it "lists the routed and the pattern matching DLQ topics" do
      assert_includes(names, routed_dlq_topic)
      assert_includes(names, pattern_dlq_topic)
      refute_includes(names, other_topic)
    end

    it { assert_equal(names.sort, names) }

    context "when no pattern is configured" do
      before { ui.dead_letter_queue_patterns = [] }

      it "lists only the routed DLQ topics" do
        assert_includes(names, routed_dlq_topic)
        refute_includes(names, pattern_dlq_topic)
      end
    end
  end
end
