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
  let(:app) { Karafka::Web::Pro::Ui::App }

  let(:topic_name) { generate_topic_name }

  let(:original_patterns) { Karafka::Web.config.ui.dead_letter_queue_patterns }

  before do
    # Memoize before the assignment below replaces the patterns, so the restore sees the original
    original_patterns
    Karafka::Web.config.ui.dead_letter_queue_patterns = [/#{topic_name}-dlq/]
  end

  after { Karafka::Web.config.ui.dead_letter_queue_patterns = original_patterns }

  describe "#index" do
    context "when there are no dlq topics" do
      before { get "dead_letter_queues" }

      it do
        assert_ok
        assert_body("No Dead Letter Queue topics exist in Kafka")
        assert_body(breadcrumbs)
        assert_body('href="/dead_letter_queues"')
        refute_body('href="/dlq"')
        assert_body('<span class="sidebar-nav-item-label">DLQ</span>')
        refute_body(pagination)
      end
    end

    context "when there are dlq topics" do
      let(:topic) { Karafka::App.consumer_groups.first.topics.first }
      let(:dlq_topic) { Karafka::App.consumer_groups.last.topics.first.name }

      before do
        topic.dead_letter_queue.stubs(:topic).returns(dlq_topic)

        get "dead_letter_queues"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body(dlq_topic)
        refute_body("No Dead Letter Queue topics exist in Kafka")
        refute_body(pagination)
      end

      it "keeps the matching topic when filtering by its name" do
        get_filtered("dead_letter_queues", dlq_topic)

        assert_ok
        assert_body(dlq_topic)
        refute_body("No results match your filter")
      end

      it "shows the filter-specific empty state when nothing matches" do
        get_filtered("dead_letter_queues", "zzz-no-such-dlq-topic")

        assert_ok
        assert_body("No results match your filter")
        refute_body(dlq_topic)
      end
    end

    context "when the routing has a share group" do
      before do
        share_name = create_topic

        draw_routes do
          share_group "it-share-#{SecureRandom.uuid}" do
            topic share_name do
              consumer Karafka::ShareConsumer
            end
          end
        end

        get "dead_letter_queues"
      end

      it do
        assert_ok
        assert_body("No Dead Letter Queue topics exist in Kafka")
      end
    end

    context "when defined DLQ name matches the topic name with a postfix" do
      let(:topic) { Karafka::App.consumer_groups.first.topics.first }
      let(:dlq_topic) { "#{topic.name}.dql" }

      before do
        topic.dead_letter_queue.stubs(:topic).returns(dlq_topic)

        create_topic(topic_name: dlq_topic)

        get "dead_letter_queues"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body(dlq_topic)
        refute_body("#{topic.name}\"")
        refute_body("No Dead Letter Queue topics exist in Kafka")
        refute_body(pagination)
      end
    end

    context "when there are topics matching the DLQ auto-discovery" do
      let(:topic) { create_topic(topic_name: topic_name) }
      let(:dlq_topic) { create_topic(topic_name: "#{topic_name}-dlq") }

      before do
        topic
        dlq_topic
        get "dead_letter_queues"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body(dlq_topic)
        refute_body("No Dead Letter Queue topics exist in Kafka")
        refute_body(pagination)
        refute_body("#{topic_name}\"")
      end
    end

    context "when the auto-discovery patterns are set through the former dlq_patterns name" do
      let(:dlq_topic) { create_topic(topic_name: "#{topic_name}-legacy") }

      before do
        Karafka::Web.config.ui.dlq_patterns = [/#{topic_name}-legacy/]
        dlq_topic
        get "dead_letter_queues"
      end

      it do
        assert_ok
        assert_body(dlq_topic)
        refute_body("No Dead Letter Queue topics exist in Kafka")
      end
    end
  end
end
