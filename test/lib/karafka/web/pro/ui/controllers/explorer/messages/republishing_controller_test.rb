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

  let(:topic) { create_topic }
  let(:target_topic) { create_topic }

  describe "#forward" do
    context "when we want to republish message from a non-existing topic" do
      before { get "explorer/messages/non-existing/0/1/forward" }

      it do
        refute(response.ok?)
        assert_equal(404, response.status)
      end
    end

    context "when message exists" do
      let(:payload) { rand.to_s }

      before do
        produce(topic, payload)
        get "explorer/messages/#{topic}/0/0/forward"
      end

      it do
        assert_ok
        assert_body(topic)
        assert_body("message-republish-form")
        refute_body(pagination)
      end
    end

    context "when message exists and internal topics are visible" do
      let(:payload) { rand.to_s }

      before do
        Karafka::Web.config.ui.visibility.internal_topics = true

        produce(topic, payload)
        get "explorer/messages/#{topic}/0/0/forward"
      end

      after { Karafka::Web.config.ui.visibility.internal_topics = false }

      it "renders the form without rejecting internal topics" do
        assert_ok
        assert_body("message-republish-form")
      end
    end

    context "when message exists in an internal topic the runtime settings show" do
      let(:topic) { create_topic(topic_name: "__#{generate_topic_name}") }
      let(:payload) { rand.to_s }

      before do
        Karafka::Web.config.ui.settings.active = true
        Karafka::Web::Pro::Settings::Store.stubs(:current).returns(
          { version: 1, settings: { ui: { visibility: { internal_topics: true } } } }
        )

        produce(topic, payload)
        get "explorer/messages/#{topic}/0/0/forward"
      end

      it "renders the form with the internal topic among the target topics" do
        assert_ok
        assert_body("message-republish-form")
        assert_body("<option\n                value=\"#{topic}\"")
      end
    end

    context "when message has a key" do
      let(:key) { SecureRandom.uuid }

      before do
        produce(topic, rand.to_s, key: key)
        get "explorer/messages/#{topic}/0/0/forward"
      end

      it "shows the source key" do
        assert_ok
        assert_body(key)
        refute_body("[Filtered]")
      end
    end

    context "when message has a key but key visibility is off" do
      let(:key) { SecureRandom.uuid }

      before do
        Karafka::Web.config.ui.policies.messages
          .stubs(:key?)
          .with { |message| message.topic == topic && message.offset.zero? }
          .returns(false)

        produce(topic, rand.to_s, key: key)
        get "explorer/messages/#{topic}/0/0/forward"
      end

      it "hides the source key" do
        assert_ok
        assert_body("message-republish-form")
        assert_body("[Filtered]")
        refute_body(key)
      end
    end
  end

  describe "#republish" do
    context "when we want to republish message from a non-existing topic" do
      before { post "explorer/messages/non-existing/0/1/republish" }

      it do
        refute(response.ok?)
        assert_equal(404, response.status)
      end
    end

    context "when message exists" do
      let(:republished) { wait_for_message(target_topic, 0, 0) }
      let(:payload) { rand.to_s }
      let(:target_partition) { 0 }
      let(:include_source_headers) { "on" }
      let(:params) do
        {
          target_topic: target_topic,
          target_partition: target_partition,
          include_source_headers: include_source_headers
        }
      end

      context "when we do not specify the target partition" do
        let(:target_partition) { "" }

        before do
          produce(topic, payload)
          post "explorer/messages/#{topic}/0/0/republish", params
        end

        it do
          assert_equal(302, response.status)
          assert_equal("/explorer/topics/#{target_topic}/0", response.location)
          assert_equal(payload, republished.raw_payload)
          assert_includes(republished.headers.keys, "source_topic")
          assert_includes(republished.headers.keys, "source_partition")
          assert_includes(republished.headers.keys, "source_offset")
        end
      end

      context "when the target partition param is entirely absent" do
        before do
          produce(topic, payload)
          post(
            "explorer/messages/#{topic}/0/0/republish",
            target_topic: target_topic,
            include_source_headers: "off"
          )
        end

        it "republishes without crashing, letting the producer pick the partition" do
          assert_equal(302, response.status)
          assert_equal(payload, republished.raw_payload)
        end
      end

      context "when we do not want source headers" do
        let(:include_source_headers) { false }

        before do
          produce(topic, payload)
          post "explorer/messages/#{topic}/0/0/republish", params
        end

        it do
          assert_equal(302, response.status)
          assert_equal("/explorer/topics/#{target_topic}/0", response.location)
          assert_equal(payload, republished.raw_payload)
          refute_includes(republished.headers.keys, "source_topic")
          refute_includes(republished.headers.keys, "source_partition")
          refute_includes(republished.headers.keys, "source_offset")
        end
      end

      context "when we specify target partition" do
        let(:target_partition) { 1 }
        let(:republished) { wait_for_message(target_topic, 1, 0) }
        let(:target_topic) { create_topic(partitions: 2) }

        before do
          produce(topic, payload)
          post "explorer/messages/#{topic}/0/0/republish", params
        end

        it do
          assert_equal(302, response.status)
          assert_equal("/explorer/topics/#{target_topic}/1", response.location)
          assert_equal(payload, republished.raw_payload)
          assert_includes(republished.headers.keys, "source_topic")
          assert_includes(republished.headers.keys, "source_partition")
          assert_includes(republished.headers.keys, "source_offset")
        end
      end

      context "when the source topic has custom key and headers deserializers" do
        let(:include_source_headers) { false }

        before do
          topic_name = topic

          draw_routes do
            topic topic_name do
              active(false)
              deserializers(
                key: ->(metadata) { "deserialized-#{metadata.raw_key}" },
                headers: ->(metadata) { metadata.raw_headers.transform_values(&:upcase) }
              )
            end
          end

          produce(topic, payload, key: "source-key", headers: { "h" => "v" })
          post "explorer/messages/#{topic}/0/0/republish", params
        end

        it "republishes the raw key and headers" do
          assert_equal(302, response.status)
          assert_equal(payload, republished.raw_payload)
          assert_equal("source-key", republished.raw_key)
          assert_equal({ "h" => "v" }, republished.raw_headers)
        end
      end

      context "when the source topic key and headers deserializers raise" do
        before do
          topic_name = topic

          draw_routes do
            topic topic_name do
              active(false)
              deserializers(
                key: ->(_metadata) { raise StandardError, "broken key deserializer" },
                headers: ->(_metadata) { raise StandardError, "broken headers deserializer" }
              )
            end
          end

          produce(topic, payload, key: "source-key", headers: { "h" => "v" })
          post "explorer/messages/#{topic}/0/0/republish", params
        end

        it "republishes the raw key and headers instead of failing" do
          assert_equal(302, response.status)
          assert_equal("source-key", republished.raw_key)
          assert_equal("v", republished.raw_headers["h"])
          assert_equal(topic, republished.raw_headers["source_topic"])
        end
      end
    end

    context "when the target topic is blank" do
      let(:payload) { rand.to_s }

      before do
        produce(topic, payload)
        post(
          "explorer/messages/#{topic}/0/0/republish",
          target_topic: "",
          include_source_headers: "off"
        )
      end

      it "re-renders the form with an error instead of producing" do
        assert_ok
        assert_body("message-republish-form")
        assert_body("non-empty string")
      end
    end

    context "when the form is re-rendered and key visibility is off" do
      let(:key) { SecureRandom.uuid }

      before do
        Karafka::Web.config.ui.policies.messages
          .stubs(:key?)
          .with { |message| message.topic == topic && message.offset.zero? }
          .returns(false)

        produce(topic, rand.to_s, key: key)
        post(
          "explorer/messages/#{topic}/0/0/republish",
          target_topic: "",
          include_source_headers: "off"
        )
      end

      it "hides the source key" do
        assert_ok
        assert_body("non-empty string")
        assert_body("[Filtered]")
        refute_body(key)
      end
    end

    context "when the target topic does not exist" do
      let(:payload) { rand.to_s }

      before do
        produce(topic, payload)
        post(
          "explorer/messages/#{topic}/0/0/republish",
          target_topic: "non-existing-target",
          include_source_headers: "off"
        )
      end

      it "re-renders the form with an error instead of producing" do
        assert_ok
        assert_body("message-republish-form")
        assert_body("Target topic does not exist")
      end
    end

    context "when the target partition is out of range" do
      let(:payload) { rand.to_s }

      before do
        produce(topic, payload)
        post(
          "explorer/messages/#{topic}/0/0/republish",
          target_topic: target_topic,
          target_partition: 999,
          include_source_headers: "off"
        )
      end

      it "re-renders the form with an error instead of producing" do
        assert_ok
        assert_body("message-republish-form")
        assert_body("does not exist for the target topic")
      end
    end

    context "when the target topic is routed and the payload is not consumable" do
      let(:payload) { "{ not valid json" }
      let(:target_topic) { create_topic }

      before do
        target_name = target_topic
        draw_routes { topic(target_name) { consumer Karafka::BaseConsumer } }

        produce(topic, payload)
        post(
          "explorer/messages/#{topic}/0/0/republish",
          target_topic: target_topic,
          include_source_headers: "off"
        )
      end

      it "re-renders the form with a consistency error instead of producing" do
        assert_ok
        assert_body("message-republish-form")
        assert_body("does not match what the topic")
      end
    end

    context "when validation is skipped for a non-consumable payload on a routed target" do
      let(:payload) { "{ not valid json" }
      let(:target_topic) { create_topic }
      let(:republished) { wait_for_message(target_topic, 0, 0) }

      before do
        target_name = target_topic
        draw_routes { topic(target_name) { consumer Karafka::BaseConsumer } }

        produce(topic, payload)
        post(
          "explorer/messages/#{topic}/0/0/republish",
          target_topic: target_topic,
          include_source_headers: "off",
          skip_validation: "on"
        )
      end

      it "republishes anyway" do
        assert_equal(302, response.status)
        assert_equal(payload, republished.raw_payload)
      end
    end

    context "when message exists but republishing is off" do
      let(:payload) { rand.to_s }

      before do
        Karafka::Web.config.ui.policies.messages.stubs(:republish?).returns(false)

        produce(topic, payload)
        post "explorer/messages/#{topic}/0/0/republish"
      end

      it do
        refute(response.ok?)
        assert_equal(403, response.status)
      end
    end
  end

  describe "routes with a topic name that is not a valid Kafka topic name" do
    before do
      Karafka::Admin.expects(:topic_info).never
      Karafka::Admin.expects(:read_watermark_offsets).never
      Karafka::Admin.expects(:read_topic).never
    end

    ["a" * 513, "a" * 250, "a%20b"].each do |invalid|
      context "when getting explorer/messages/an invalid topic/0/0/forward" do
        before { get "explorer/messages/#{invalid}/0/0/forward" }

        it { assert_equal(404, response.status) }
      end

      context "when posting explorer/messages/an invalid topic/0/0/republish" do
        before { post "explorer/messages/#{invalid}/0/0/republish" }

        it { assert_equal(404, response.status) }
      end
    end
  end
end
