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

  let(:topic) { create_topic(partitions: 2) }
  let(:other_topic) { create_topic }
  let(:consumer_group_id) { SecureRandom.uuid }
  let(:policy) { Karafka::Web.config.ui.policies.consumer_groups }
  let(:path) { "consumer_groups/#{consumer_group_id}/reset" }
  let(:committed) do
    Karafka::Admin
      .read_committed_offsets(consumer_group_id)
      .fetch(consumer_group_id)
  end

  before do
    produce_many(topic, Array.new(10) { |i| i.to_s }, partition: 0)
    produce_many(topic, Array.new(20) { |i| i.to_s }, partition: 1)
    produce_many(other_topic, Array.new(5) { |i| i.to_s })
    Karafka::Admin.seek_consumer_group(
      consumer_group_id,
      { topic => { 0 => 3, 1 => 4 }, other_topic => { 0 => 1 } }
    )
  end

  describe "#edit" do
    context "when resetting is not allowed by the default policy" do
      before { get path }

      it { assert_equal(403, response.status) }
    end

    context "when resetting is allowed" do
      before { policy.stubs(:reset_offsets?).returns(true) }

      context "when the consumer group does not exist" do
        before { get "consumer_groups/#{SecureRandom.uuid}/reset" }

        it { assert_equal(404, response.status) }
      end

      context "when no offset type is selected" do
        before { get path }

        it "shows the form with the group topics and no preview" do
          assert_ok
          assert_title("Reset Offsets of Consumer Group #{consumer_group_id}")
          assert_body("Offsets Reset Warning")
          assert_body(%(<option value="#{topic}"))
          assert_body(%(<option value="#{other_topic}"))
          refute_body("New offset")
        end
      end

      context "when previewing a reset of one topic to the latest offsets" do
        before { get path, topic: topic, offset_type: "latest" }

        it "shows old and new offsets of that topic only and does not change them" do
          assert_ok
          assert_body("New offset")
          assert_body("<td>10</td>")
          assert_body("<td>20</td>")
          refute_body("<td>#{other_topic}</td>")
          assert_body("Reset Offsets")
          assert_equal({ 0 => 3, 1 => 4 }, committed.fetch(topic))
        end
      end

      context "when previewing a reset of all topics to an offset" do
        before { get path, offset_type: "offset", offset: "2" }

        it "lists all the topics with the new offset" do
          assert_ok
          assert_body("<td>#{topic}</td>")
          assert_body("<td>#{other_topic}</td>")
        end
      end

      context "when previewing a reset to a timestamp after the last message" do
        before { get path, topic: topic, offset_type: "timestamp", timestamp: "4102444800000" }

        it "resolves it to the high watermarks" do
          assert_ok
          assert_body("<td>10</td>")
          assert_body("<td>20</td>")
        end
      end

      context "when the input is invalid" do
        %w[abc -1 5abc].each do |value|
          it "rejects offset #{value}" do
            get path, offset_type: "offset", offset: value

            assert_ok
            assert_body("must be an integer between 0 and 9223372036854775807")
            refute_body("New offset")
          end
        end

        %w[abc -1 5abc 9223372036854775808].each do |value|
          it "rejects timestamp #{value}" do
            get path, offset_type: "timestamp", timestamp: value

            assert_ok
            assert_body("must be a Kafka message timestamp with ms precision")
            refute_body("New offset")
          end
        end

        it "rejects an offset above the Kafka offsets range" do
          get path, offset_type: "offset", offset: "9223372036854775808"

          assert_ok
          assert_body("must be an integer between 0 and 9223372036854775807")
          refute_body("New offset")
        end

        it "accepts the highest Kafka offset" do
          get path, topic: topic, offset_type: "offset", offset: "9223372036854775807"

          assert_ok
          assert_body("<td>9223372036854775807</td>")
        end

        it "rejects an unknown offset type" do
          get path, offset_type: "middle"

          assert_body("must be earliest, latest, timestamp or offset")
        end

        it "rejects a topic the group has no offsets for" do
          get path, topic: "non-existing", offset_type: "earliest"

          assert_body("Consumer group has no committed offsets for this topic")
        end
      end
    end
  end

  describe "#update" do
    context "when resetting is not allowed by the default policy" do
      before { post path, topic: topic, offset_type: "earliest" }

      it "does not reset the offsets" do
        assert_equal(403, response.status)
        assert_equal({ 0 => 3, 1 => 4 }, committed.fetch(topic))
      end
    end

    context "when resetting is allowed" do
      before { policy.stubs(:reset_offsets?).returns(true) }

      context "when resetting one topic to the earliest offsets" do
        before { post path, topic: topic, offset_type: "earliest" }

        it "moves only that topic and redirects to the committed offsets" do
          assert_equal(302, response.status)
          assert(response.location.end_with?("/consumer_groups/#{consumer_group_id}/offsets"))
          assert_includes(flash[:success], "have been reset")
          assert_equal({ 0 => 0, 1 => 0 }, committed.fetch(topic))
          assert_equal({ 0 => 1 }, committed.fetch(other_topic))
        end
      end

      context "when resetting all topics to the latest offsets" do
        before { post path, offset_type: "latest" }

        it "moves all of them" do
          assert_equal(302, response.status)
          assert_equal({ 0 => 10, 1 => 20 }, committed.fetch(topic))
          assert_equal({ 0 => 5 }, committed.fetch(other_topic))
        end
      end

      context "when resetting to an offset" do
        before { post path, topic: topic, offset_type: "offset", offset: "7" }

        it { assert_equal({ 0 => 7, 1 => 7 }, committed.fetch(topic)) }
      end

      context "when resetting to a timestamp before the first message" do
        before { post path, topic: topic, offset_type: "timestamp", timestamp: "946684800000" }

        it { assert_equal({ 0 => 0, 1 => 0 }, committed.fetch(topic)) }
      end

      context "when the input is invalid" do
        before { post path, topic: topic, offset_type: "offset", offset: "x" }

        it "shows the error and keeps the offsets" do
          assert_ok
          assert_body("must be an integer between 0 and 9223372036854775807")
          assert_equal({ 0 => 3, 1 => 4 }, committed.fetch(topic))
        end
      end

      context "when the offset is above the Kafka offsets range" do
        before { post path, topic: topic, offset_type: "offset", offset: "99999999999999999999" }

        it "shows the error and keeps the offsets" do
          assert_ok
          assert_body("must be an integer between 0 and 9223372036854775807")
          assert_equal({ 0 => 3, 1 => 4 }, committed.fetch(topic))
        end
      end

      context "when Kafka rejects it because the consumer group has members" do
        before do
          Karafka::Admin
            .stubs(:seek_consumer_group)
            .raises(Karafka::Errors::ConsumerGroupNotEmptyError, consumer_group_id)

          post path, topic: topic, offset_type: "earliest"
        end

        it { assert_ok }
      end

      context "when the reset fails because of an rdkafka error" do
        before do
          Karafka::Admin
            .stubs(:seek_consumer_group)
            .raises(Rdkafka::RdkafkaError.new(Rdkafka::Bindings::RD_KAFKA_RESP_ERR__TIMED_OUT))

          post path, topic: topic, offset_type: "earliest"
        end

        it "shows the error" do
          assert_ok
          assert_body("Offsets Reset Warning")
        end
      end
    end
  end

  describe "timestamp resolution between messages" do
    let(:timed_topic) { create_topic(partitions: 2) }
    let(:base_time) { Time.utc(2026, 1, 1) }
    # 00:03, in ms
    let(:reset_timestamp) { ((base_time.to_i + 180) * 1_000).to_s }

    before do
      policy.stubs(:reset_offsets?).returns(true)

      [0, 1].each do |partition|
        5.times do |i|
          Karafka.producer.produce_sync(
            topic: timed_topic,
            partition: partition,
            payload: i.to_s,
            timestamp: base_time + (i * 60) + (partition * 120)
          )
        end
      end

      Karafka::Admin.seek_consumer_group(consumer_group_id, { timed_topic => { 0 => 0, 1 => 0 } })
    end

    # 00:03 is the 4th message of partition 0 (offset 3) and the 2nd of partition 1 (offset 1)
    it "previews the first offsets at or after the timestamp" do
      get path, topic: timed_topic, offset_type: "timestamp", timestamp: reset_timestamp

      assert_ok
      assert_match(%r{<td>0</td>\s*<td>0</td>\s*<td>3</td>}, body)
      assert_match(%r{<td>1</td>\s*<td>0</td>\s*<td>1</td>}, body)
    end

    it "moves the offsets to them" do
      post path, topic: timed_topic, offset_type: "timestamp", timestamp: reset_timestamp

      assert_equal(302, response.status)
      assert_equal({ 0 => 3, 1 => 1 }, committed.fetch(timed_topic))
    end
  end

  describe "consumer group with members" do
    let(:consumer) do
      Rdkafka::Config.new(
        Karafka::App.config.kafka.merge(
          "group.id": consumer_group_id,
          "client.id": "resets-controller-test",
          "enable.auto.commit": false
        )
      ).consumer
    end

    before do
      policy.stubs(:reset_offsets?).returns(true)
      join_consumer_group(consumer, topic)
    end

    after { consumer.close }

    it "shows the preview without the submit button" do
      get path, topic: topic, offset_type: "earliest"

      assert_ok
      assert_body("Consumer Group Has Members")
      assert_body("New offset")
      refute_body("btn-lockable confirm-action")
      assert_body(%(title="The offsets cannot be reset while the consumer group has members"))
    end

    it "keeps the offsets on submit" do
      post path, topic: topic, offset_type: "earliest"

      assert_ok
      assert_body("Consumer Group Has Members")
      assert_equal({ 0 => 3, 1 => 4 }, committed.fetch(topic))
    end
  end
end
