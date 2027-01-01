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

  let(:topic) { create_topic(partitions: partitions) }
  let(:search_button) { 'title="Search in this topic"' }
  let(:topic_no_data) { "This topic is empty and does not contain any data" }
  let(:partition_no_data) { "This partition is empty and does not contain any data" }
  let(:partitions) { 1 }

  describe "#topic" do
    context "when we view topic without any messages" do
      before { get "scheduled_messages/explorer/topics/#{topic}" }

      it do
        assert_ok
        assert_body("This topic is empty and does not contain any data")
        assert_body(breadcrumbs)
        refute_body("total: 1")
        refute_body(pagination)
        refute_body(search_button)
        assert_body(disabled_action(topic_no_data))
      end
    end

    context "when topic has more partitions than fit on a page" do
      let(:partitions) { 30 }
      let(:no_data_on_page) { "This page does not contain any data from its partitions" }
      let(:schedule) { { "schedule_source_type" => "schedule" } }

      context "when none of the partitions has data" do
        it "expect to report an empty topic on each page" do
          ["", "?page=2"].each do |page|
            get "scheduled_messages/explorer/topics/#{topic}#{page}"

            assert_ok
            assert_body(topic_no_data)
            assert_body(disabled_action(topic_no_data))
            refute_body(search_button)
            refute_body(no_data_on_page)
          end
        end
      end

      context "when only the last partition has data" do
        before { produce_many(topic, %w[1], partition: 29, headers: schedule) }

        it "expect the first page to lead to the data instead of reporting an empty topic" do
          get "scheduled_messages/explorer/topics/#{topic}"

          assert_ok
          assert_body(no_data_on_page)
          assert_body(search_button)
          assert_body("page=2")
          refute_body(topic_no_data)

          get "scheduled_messages/explorer/topics/#{topic}?page=2"

          assert_ok
          assert_body("topics/#{topic}/29/0")
          refute_body(no_data_on_page)
        end
      end

      context "when an empty page is between pages with data" do
        before do
          produce_many(topic, Array.new(5, "1"), partition: 0, headers: schedule)
          produce_many(topic, Array.new(30, "1"), partition: 29, headers: schedule)
          get "scheduled_messages/explorer/topics/#{topic}?page=3"
        end

        it do
          assert_ok
          assert_body(no_data_on_page)
          assert_body("page=4")
          refute_body(no_meaningful_results)
          refute_body(topic_no_data)
        end
      end

      context "when we request a page above available elements" do
        before do
          produce_many(topic, %w[1], partition: 29, headers: schedule)
          get "scheduled_messages/explorer/topics/#{topic}?page=100"
        end

        it do
          assert_ok
          assert_body(no_meaningful_results)
          refute_body(no_data_on_page)
          refute_body(topic_no_data)
        end
      end
    end

    context "when we view topic with one tombstone message" do
      before do
        produce_many(topic, [nil], headers: { "schedule_source_type" => "tombstone" })
        get "scheduled_messages/explorer/topics/#{topic}"
      end

      it do
        assert_ok
        assert_body("total: 1")
        assert_body(breadcrumbs)
        assert_body(search_button)
        refute_body(pagination)
      end
    end

    context "when we view topic with messages with incorrect type" do
      before do
        produce_many(topic, [nil], headers: { "schedule_source_type" => "something else" })
        get "scheduled_messages/explorer/topics/#{topic}"
      end

      it do
        assert_ok
        assert_body("total: 1")
        assert_body(breadcrumbs)
        assert_body(search_button)
        assert_body("This offset does not contain any recognized data type.")
        refute_body(pagination)
      end
    end

    context "when we view topic with one cancel message" do
      before do
        produce_many(topic, [nil], headers: { "schedule_source_type" => "cancel" })
        get "scheduled_messages/explorer/topics/#{topic}"
      end

      it do
        assert_ok
        assert_body("total: 1")
        assert_body("cancel")
        assert_body(breadcrumbs)
        assert_body(search_button)
        refute_body(pagination)
      end
    end

    context "when we view a topic with one scheduled message" do
      before do
        produce(
          topic,
          "1",
          key: "list-row-key",
          headers: { "schedule_source_type" => "schedule" }
        )
        ObjectSpace.expects(:trace_object_allocations_start).never

        get "scheduled_messages/explorer/topics/#{topic}"
      end

      it do
        assert_ok
        assert_body("total: 1")
        assert_body("list-row-key")
        assert_body("explorer/topics/#{topic}/0/0")
      end
    end

    context "when we view topic with one message with broken key" do
      let(:key_deserializer) { ->(_headers) { raise } }

      before do
        topic_name = topic
        deserializer = key_deserializer

        draw_routes do
          topic topic_name do
            active(false)
            # This will crash key deserialization, since it requires json
            deserializers(key: deserializer)
          end
        end

        produce_many(topic, [nil], key: "{", headers: { "schedule_source_type" => "schedule" })
        get "scheduled_messages/explorer/topics/#{topic}"
      end

      it do
        assert_ok
        assert_body("total: 1")
        assert_body(breadcrumbs)
        assert_body("[Deserialization Failed]")
        refute_body(pagination)
      end
    end

    context "when we view first page from a topic with one partition with data" do
      before do
        produce_many(topic, Array.new(30, "1"), headers: { "schedule_source_type" => "schedule" })
        get "scheduled_messages/explorer/topics/#{topic}"
      end

      it do
        assert_ok
        assert_body('<span class="badge  badge-primary">schedule</span>')
        assert_body(breadcrumbs)
        assert_body(pagination)
        assert_body("#{topic}/0/5")
      end
    end

    context "when we view first page from a topic with one partition with transactional data" do
      before do
        produce_many(
          topic,
          Array.new(30, "1"),
          type: :transactional,
          headers: { "schedule_source_type" => "schedule" }
        )
        get "scheduled_messages/explorer/topics/#{topic}"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body(pagination)
        assert_body("#{topic}/0/6")
        assert_body("#{topic}/0/29")
        assert_body(compacted_or_transactional_offset)
        assert_body(search_button)
        refute_body("#{topic}/0/30")
        refute_body("#{topic}/0/4")
      end
    end
  end

  describe "#partition" do
    let(:no_data) { "This partition is empty and does not contain any data" }

    context "when given partition does not exist" do
      before { get "scheduled_messages/explorer/topics/#{topic}/1" }

      it do
        refute(response.ok?)
        assert_equal(404, response.status)
      end
    end

    context "when no data in the given partition" do
      before { get "scheduled_messages/explorer/topics/#{topic}/0" }

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body(no_data)
        refute_body("high: 0")
        refute_body("low: 0")
        refute_body("Watermark offsets")
        refute_body(pagination)
        refute_body(search_button)
        assert_body(disabled_action(partition_no_data))
        refute_body("offset-lookup-datepicker")
        refute_body("timestamp-form")
      end
    end

    context "when single result in a given partition is present" do
      before do
        produce(topic, "1")
        get "scheduled_messages/explorer/topics/#{topic}/0"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("Watermark offsets")
        assert_body("high: 1")
        assert_body("low: 0")
        assert_body(search_button)
        refute_body(no_data)
        refute_body(pagination)
      end
    end

    context "when only single transactional result in a given partition is present" do
      before do
        produce(topic, "1", type: :transactional)
        get "scheduled_messages/explorer/topics/#{topic}/0"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("Watermark offsets")
        assert_body("high: 2")
        assert_body("low: 0")
        refute_body(no_data)
        refute_body(pagination)
      end
    end

    context "when compacted results are present in a partition" do
      before do
        produce(topic, "1")

        Karafka::Web::Ui::Models::Message.stubs(:offset_page).returns([false, [[0, 0]], false])

        get "scheduled_messages/explorer/topics/#{topic}/0"
      end

      it do
        assert_ok
        assert_body(breadcrumbs)
        assert_body("Watermark offsets")
        assert_body("high: 1")
        assert_body("low: 0")
        refute_body(no_data)
        refute_body(pagination)
      end
    end

    context "when there are multiple pages" do
      before { produce_many(topic, Array.new(100, "1")) }

      context "when we view the from the highest available offset" do
        before { get "scheduled_messages/explorer/topics/#{topic}/0?offset=99" }

        it do
          assert_ok
          assert_body(breadcrumbs)
          assert_body("Watermark offsets")
          assert_body("high: 100")
          assert_body("low: 0")
          assert_body(pagination)
          assert_body("/explorer/topics/#{topic}/0/99")
          refute_body("/explorer/topics/#{topic}/0/98")
          refute_body("/explorer/topics/#{topic}/0/100")
          refute_body(no_data)
        end
      end

      context "when we view the from the highest full page" do
        before { get "scheduled_messages/explorer/topics/#{topic}/0?offset=75" }

        it do
          assert_ok
          assert_body(breadcrumbs)
          assert_body("Watermark offsets")
          assert_body("high: 100")
          assert_body("low: 0")
          assert_body(pagination)
          assert_body("/explorer/topics/#{topic}/0/99")
          assert_body("/explorer/topics/#{topic}/0/75")
          refute_body("/explorer/topics/#{topic}/0/100")
          refute_body("/explorer/topics/#{topic}/0/74")
          refute_body(no_data)
          # 26 because 25 for details + one for breadcrumbs
          assert_equal(26, body.scan("href=\"/explorer/topics/#{topic}/0/").count)
        end
      end

      context "when we view the lowest offsets" do
        before { get "scheduled_messages/explorer/topics/#{topic}/0?offset=0" }

        it do
          assert_ok
          assert_body(breadcrumbs)
          assert_body("Watermark offsets")
          assert_body("high: 100")
          assert_body("low: 0")
          assert_body(pagination)
          assert_body("/explorer/topics/#{topic}/0/0")
          assert_body("/explorer/topics/#{topic}/0/24")
          refute_body("/explorer/topics/#{topic}/0/99")
          refute_body("/explorer/topics/#{topic}/0/75")
          refute_body("/explorer/topics/#{topic}/0/25")
          refute_body(no_data)
          # 26 because 25 for details + one for breadcrumbs
          assert_equal(26, body.scan("href=\"/explorer/topics/#{topic}/0/").count)
        end
      end

      context "when we go way above the existing offsets" do
        before { get "scheduled_messages/explorer/topics/#{topic}/0?offset=1000" }

        it do
          assert_ok
          assert_body(breadcrumbs)
          refute_body("This page does not contain any data")
          assert_body("Watermark offsets")
          assert_body("high: 100")
          assert_body("low: 0")
          assert_body(pagination)
          assert_body("/explorer/topics/#{topic}/0/99")
          assert_body("/explorer/topics/#{topic}/0/75")
          refute_body("/explorer/topics/#{topic}/0/74")
          refute_body("/explorer/topics/#{topic}/0/100")
        end
      end
    end
  end

  describe "#closest" do
    let(:now_in_ms) { (Time.now.to_f * 1_000).round }

    context "when requested topic does not exist with date" do
      before { get "scheduled_messages/explorer/topic/100/closest/2023-10-10/12:12:12" }

      it do
        refute(response.ok?)
        assert_equal(404, response.status)
      end
    end

    context "when requested topic does not exist with timestamp" do
      before { get "scheduled_messages/explorer/topic/100/closest/0" }

      it do
        refute(response.ok?)
        assert_equal(404, response.status)
      end
    end

    context "when requested date is not a valid date" do
      before { get "scheduled_messages/explorer/topic/100/closest/2023-13-10/27:12:12" }

      it do
        refute(response.ok?)
        assert_equal(404, response.status)
      end
    end

    context "when requested date is not a valid timestamp" do
      before { get "scheduled_messages/explorer/topic/100/closest/03142341231" }

      it do
        refute(response.ok?)
        assert_equal(404, response.status)
      end
    end

    context "when we have only one older message with date" do
      before do
        produce(topic, "1")
        get "scheduled_messages/explorer/topics/#{topic}/0/closest/2100-01-01/12:00:12"
      end

      it do
        assert_equal(302, response.status)
        assert_equal("/scheduled_messages/explorer/topics/#{topic}/0", response.location)
      end
    end

    context "when we have only one older message with timestamp" do
      before do
        produce(topic, "1")
        get "scheduled_messages/explorer/topics/#{topic}/0/closest/#{now_in_ms + 100_000}"
      end

      it do
        assert_equal(302, response.status)
        assert_equal("/scheduled_messages/explorer/topics/#{topic}/0", response.location)
      end
    end

    context "when we have many messages and we request earlier time" do
      before do
        produce_many(topic, Array.new(100, "1"))
        get "scheduled_messages/explorer/topics/#{topic}/0/closest/2000-01-01/12:00:12"
      end

      it do
        assert_equal(302, response.status)
        assert_equal("/scheduled_messages/explorer/topics/#{topic}/0?offset=0", response.location)
      end
    end

    context "when we have many messages and we request earlier timestamp" do
      before do
        produce_many(topic, Array.new(100, "1"))
        get "scheduled_messages/explorer/topics/#{topic}/0/closest/#{now_in_ms - 100_000}"
      end

      it do
        assert_equal(302, response.status)
        assert_equal("/scheduled_messages/explorer/topics/#{topic}/0?offset=0", response.location)
      end
    end

    context "when we have many messages and we request earlier time on a higher partition" do
      let(:partitions) { 2 }

      before do
        produce_many(topic, Array.new(100, "1"), partition: 1)
        get "scheduled_messages/explorer/topics/#{topic}/1/closest/2000-01-01/12:00:12"
      end

      it do
        assert_equal(302, response.status)
        assert_equal("/scheduled_messages/explorer/topics/#{topic}/1?offset=0", response.location)
      end
    end

    context "when we have many messages and we request earlier timestamp on a higher partition" do
      let(:partitions) { 2 }

      before do
        produce_many(topic, Array.new(100, "1"), partition: 1)
        get "scheduled_messages/explorer/topics/#{topic}/1/closest/#{now_in_ms - 100_000}"
      end

      it do
        assert_equal(302, response.status)
        assert_equal("/scheduled_messages/explorer/topics/#{topic}/1?offset=0", response.location)
      end
    end

    context "when we have many messages and we request later time" do
      before do
        produce_many(topic, Array.new(100, "1"))
        get "scheduled_messages/explorer/topics/#{topic}/0/closest/2100-01-01/12:00:12"
      end

      it do
        assert_equal(302, response.status)
        assert_equal("/scheduled_messages/explorer/topics/#{topic}/0", response.location)
      end
    end

    context "when we have many messages and we request later timestamp" do
      before do
        produce_many(topic, Array.new(100, "1"))
        get "scheduled_messages/explorer/topics/#{topic}/0/closest/#{now_in_ms + 100_000}"
      end

      it do
        assert_equal(302, response.status)
        assert_equal("/scheduled_messages/explorer/topics/#{topic}/0", response.location)
      end
    end

    context "when we request a time on an empty topic partition" do
      before { get "scheduled_messages/explorer/topics/#{topic}/0/closest/2100-01-01/12:00:12" }

      it do
        assert_equal(302, response.status)
        assert_equal("/scheduled_messages/explorer/topics/#{topic}/0", response.location)
      end
    end

    context "when we request a timestamp on an empty topic partition" do
      before { get "scheduled_messages/explorer/topics/#{topic}/0/closest/#{now_in_ms}" }

      it do
        assert_equal(302, response.status)
        assert_equal("/scheduled_messages/explorer/topics/#{topic}/0", response.location)
      end
    end
  end
end
