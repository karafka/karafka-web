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

  describe "#build" do
    context "when the topic does not exist" do
      before { get "explorer/messages/non-existing/publish" }

      it do
        refute(response.ok?)
        assert_equal(404, response.status)
      end
    end

    context "when the topic exists" do
      before { get "explorer/messages/#{topic}/publish" }

      it do
        assert_ok
        assert_title("Publish Message to #{topic}")
        assert_body(topic)
        assert_body("message-publish-form")
        refute_body(pagination)
      end
    end

    context "when publishing is off" do
      before do
        Karafka::Web.config.ui.policies.messages.stubs(:publish?).returns(false)

        get "explorer/messages/#{topic}/publish"
      end

      it do
        refute(response.ok?)
        assert_equal(403, response.status)
      end
    end

    context "when a partition is provided (e.g. from a per-partition view)" do
      let(:topic) { create_topic(partitions: 2) }

      before { get "explorer/messages/#{topic}/publish?partition=1" }

      it "preselects that partition in the form" do
        assert_ok
        assert_match(/value="1"\s+selected/, response.body)
      end
    end

    context "when the topic is not in the routing" do
      before { get "explorer/messages/#{topic}/publish" }

      it "forces skip-validation on, disabled, with a not-routed explanation" do
        assert_ok
        assert_body("not in the Karafka routing")
        assert_match(/value="on"[\s\S]{0,120}disabled/, response.body)
      end
    end

    context "when the topic is in the routing" do
      before do
        topic_name = topic
        draw_routes { topic(topic_name) { consumer Karafka::BaseConsumer } }

        get "explorer/messages/#{topic}/publish"
      end

      it "offers an enabled skip-validation toggle without the not-routed note" do
        assert_ok
        refute_body("not in the Karafka routing")
        refute_match(/value="on"[\s\S]{0,120}disabled/, response.body)
      end
    end
  end

  describe "#publish" do
    let(:payload) { rand.to_s }
    let(:published) { wait_for_message(topic, 0, 0) }

    context "when the topic does not exist" do
      before { post "explorer/messages/non-existing/publish", payload: payload }

      it do
        refute(response.ok?)
        assert_equal(404, response.status)
      end
    end

    context "when publishing is off" do
      before do
        Karafka::Web.config.ui.policies.messages.stubs(:publish?).returns(false)

        post "explorer/messages/#{topic}/publish", payload: payload
      end

      it do
        refute(response.ok?)
        assert_equal(403, response.status)
      end
    end

    context "when we publish with only a payload" do
      before { post "explorer/messages/#{topic}/publish", payload: payload }

      it do
        assert_equal(302, response.status)
        assert_equal("/explorer/topics/#{topic}", response.location)
        assert_equal(payload, published.raw_payload)
        assert_nil(published.raw_key)
      end
    end

    context "when the payload is arbitrary non-JSON text" do
      let(:payload) { "  not json at all  " }

      before { post "explorer/messages/#{topic}/publish", payload: payload }

      it "produces it verbatim as raw bytes" do
        assert_equal(302, response.status)
        assert_equal(payload, published.raw_payload)
      end
    end

    context "when the payload contains invalid UTF-8 bytes" do
      let(:payload) { (+"bin\xFFary").force_encoding("UTF-8") }

      before { post "explorer/messages/#{topic}/publish", payload: payload }

      it "produces it verbatim because Kafka payloads are binary" do
        assert_equal(302, response.status)
        assert_equal(payload.b, published.raw_payload.b)
      end
    end

    context "when the key contains invalid UTF-8 bytes" do
      let(:key) { (+"bin\xFFary").force_encoding("UTF-8") }

      before { post "explorer/messages/#{topic}/publish", payload: payload, key: key }

      it "produces it verbatim because Kafka keys are binary" do
        assert_equal(302, response.status)
        assert_equal(key.b, published.raw_key.b)
      end
    end

    context "when the partition contains invalid UTF-8 bytes" do
      before do
        post(
          "explorer/messages/#{topic}/publish",
          payload: payload,
          partition: (+"0\xFF").force_encoding("UTF-8")
        )
      end

      it "refuses the request with the 400 page and produces nothing" do
        assert_equal(400, last_response.status)
        assert_body("Bad request.")
        assert_empty(Karafka::Admin.read_topic(topic, 0, 10))
      end
    end

    context "when we publish a tombstone" do
      before do
        post(
          "explorer/messages/#{topic}/publish",
          payload: "ignored",
          tombstone: "on",
          key: "some-key"
        )
      end

      it "produces a null payload, ignoring the entered payload" do
        assert_equal(302, response.status)
        assert_nil(published.raw_payload)
        assert_equal("some-key", published.key)
      end
    end

    context "when we publish with a key" do
      let(:key) { "my-key" }

      before { post "explorer/messages/#{topic}/publish", payload: payload, key: key }

      it do
        assert_equal(302, response.status)
        assert_equal(payload, published.raw_payload)
        assert_equal(key, published.key)
      end
    end

    context "when we publish with an explicit partition" do
      let(:topic) { create_topic(partitions: 2) }
      let(:published) { wait_for_message(topic, 1, 0) }

      before { post "explorer/messages/#{topic}/publish", payload: payload, partition: 1 }

      it do
        assert_equal(302, response.status)
        assert_equal(payload, published.raw_payload)
        assert_equal(1, published.partition)
      end
    end

    context "when we publish with headers" do
      before do
        post(
          "explorer/messages/#{topic}/publish",
          payload: payload,
          # includes a blank line which must be tolerated
          headers: "source: web-ui\nkind: manual\n\n"
        )
      end

      it do
        assert_equal(302, response.status)
        assert_equal(payload, published.raw_payload)
        assert_equal("web-ui", published.headers["source"])
        assert_equal("manual", published.headers["kind"])
      end
    end

    context "when a header line is malformed (no colon)" do
      before do
        post(
          "explorer/messages/#{topic}/publish",
          payload: "hello",
          headers: "source: web-ui\nno-colon-line"
        )
      end

      it "re-renders the form with an error instead of producing" do
        assert_ok
        assert_body("message-publish-form")
        assert_body("Each header must be on its own line")
      end
    end

    context "when the requested partition does not exist on the topic" do
      before do
        post "explorer/messages/#{topic}/publish", payload: "hello", partition: 999
      end

      it "re-renders the form with an error instead of producing" do
        assert_ok
        assert_body("message-publish-form")
        assert_body("Selected partition does not exist")
      end
    end

    context "when the topic is routed and the payload matches its deserializer" do
      before do
        topic_name = topic
        draw_routes { topic(topic_name) { consumer Karafka::BaseConsumer } }

        post "explorer/messages/#{topic}/publish", payload: '{"a":1}'
      end

      it "publishes it" do
        assert_equal(302, response.status)
        assert_equal('{"a":1}', published.raw_payload)
      end
    end

    context "when the topic is routed and the payload does not match its deserializer" do
      before do
        topic_name = topic
        draw_routes { topic(topic_name) { consumer Karafka::BaseConsumer } }

        post "explorer/messages/#{topic}/publish", payload: "{ not valid json"
      end

      it "re-renders with a consistency error instead of producing" do
        assert_ok
        assert_body("message-publish-form")
        assert_body("does not match what the topic")
      end
    end

    context "when payload validation is skipped for a non-conforming payload" do
      before do
        topic_name = topic
        draw_routes { topic(topic_name) { consumer Karafka::BaseConsumer } }

        post(
          "explorer/messages/#{topic}/publish",
          payload: "{ not valid json",
          skip_validation: "on"
        )
      end

      it "publishes it anyway" do
        assert_equal(302, response.status)
        assert_equal("{ not valid json", published.raw_payload)
      end
    end

    context "when the routed deserializer error quotes the invalid payload bytes" do
      before do
        topic_name = topic

        quoter =
          Class.new do
            def call(message)
              raise ArgumentError, "cannot parse: #{message.raw_payload}"
            end
          end.new

        draw_routes do
          topic(topic_name) do
            consumer Karafka::BaseConsumer
            deserializers(payload: quoter)
          end
        end

        post "explorer/messages/#{topic}/publish", payload: (+"a\xFFb").force_encoding("UTF-8")
      end

      it "re-renders with the consistency error instead of failing" do
        assert_ok
        assert_body("message-publish-form")
        assert_body("does not match what the topic")
      end
    end

    context "when the routed deserializer error quotes the payload as binary bytes" do
      before do
        topic_name = topic

        quoter =
          Class.new do
            def call(message)
              raise ArgumentError, "cannot parse: #{message.raw_payload.b}"
            end
          end.new

        draw_routes do
          topic(topic_name) do
            consumer Karafka::BaseConsumer
            deserializers(payload: quoter)
          end
        end

        post "explorer/messages/#{topic}/publish", payload: "ż"
      end

      it "re-renders with the consistency error instead of failing" do
        assert_ok
        assert_body("message-publish-form")
        assert_body("does not match what the topic")
      end
    end

    context "when the routed deserializer error quotes the invalid key bytes" do
      before do
        topic_name = topic

        quoter =
          Class.new do
            def call(message)
              raise ArgumentError, "cannot parse key: #{message.key}"
            end
          end.new

        draw_routes do
          topic(topic_name) do
            consumer Karafka::BaseConsumer
            deserializers(payload: quoter)
          end
        end

        post(
          "explorer/messages/#{topic}/publish",
          payload: "ok",
          key: (+"k\xFF").force_encoding("UTF-8")
        )
      end

      it "re-renders with the consistency error instead of failing" do
        assert_ok
        assert_body("message-publish-form")
        assert_body("does not match what the topic")
      end
    end

    context "when a header value contains invalid UTF-8 bytes" do
      before do
        post(
          "explorer/messages/#{topic}/publish",
          payload: payload,
          headers: (+"source: web\xFF").force_encoding("UTF-8")
        )
      end

      it "produces the header bytes verbatim because Kafka headers are binary" do
        assert_equal(302, response.status)
        assert_equal("web\xFF".b, published.headers["source"].b)
      end
    end

    context "when a header name contains invalid UTF-8 bytes" do
      before do
        post(
          "explorer/messages/#{topic}/publish",
          payload: payload,
          headers: (+"so\xFFurce: web").force_encoding("UTF-8")
        )
      end

      it "produces the header bytes verbatim" do
        assert_equal(302, response.status)

        header = published.headers.find { |name, _| name.b == "so\xFFurce".b }

        assert(header, "the header with the invalid bytes should be produced")
        assert_equal("web".b, header.last.b)
      end
    end

    context "when payload_file is a plain string with invalid UTF-8 bytes" do
      before do
        post(
          "explorer/messages/#{topic}/publish",
          payload: payload,
          payload_file: (+"x\xFF").force_encoding("UTF-8")
        )
      end

      it "publishes the text payload because a non-upload payload_file is ignored" do
        assert_equal(302, response.status)
        assert_equal(payload, published.raw_payload)
      end
    end

    context "when we publish an uploaded file as the payload" do
      let(:file_content) { "binary\x00payload-#{rand}".b }
      let(:upload) do
        tempfile = Tempfile.new(%w[payload .bin])
        tempfile.binmode
        tempfile.write(file_content)
        tempfile.rewind
        Rack::Test::UploadedFile.new(tempfile.path, "application/octet-stream", true)
      end

      before { post "explorer/messages/#{topic}/publish", payload_file: upload }

      it "produces the uploaded file bytes as the payload" do
        assert_equal(302, response.status)
        assert_equal(file_content, published.raw_payload)
      end
    end

    context "when both a payload text and an uploaded file are provided" do
      let(:file_content) { "from-file-#{rand}" }
      let(:upload) do
        tempfile = Tempfile.new(%w[payload .bin])
        tempfile.binmode
        tempfile.write(file_content)
        tempfile.rewind
        Rack::Test::UploadedFile.new(tempfile.path, "application/octet-stream", true)
      end

      before do
        post(
          "explorer/messages/#{topic}/publish",
          payload: "from-text",
          payload_file: upload
        )
      end

      it "prefers the uploaded file over the text" do
        assert_equal(302, response.status)
        assert_equal(file_content, published.raw_payload)
      end
    end

    context "when an empty file is uploaded alongside a text payload" do
      let(:upload) do
        tempfile = Tempfile.new(%w[payload .bin])
        tempfile.rewind
        Rack::Test::UploadedFile.new(tempfile.path, "application/octet-stream", true)
      end

      before do
        post "explorer/messages/#{topic}/publish", payload: payload, payload_file: upload
      end

      it "falls back to the text payload instead of publishing empty bytes" do
        assert_equal(302, response.status)
        assert_equal(payload, published.raw_payload)
      end
    end

    context "when files are uploaded under names that are not exempt from the encoding check" do
      let(:upload) do
        tempfile = Tempfile.new(%w[doc .txt])
        tempfile.write("plain text")
        tempfile.rewind
        Rack::Test::UploadedFile.new(tempfile.path, "text/plain", true)
      end

      before do
        post(
          "explorer/messages/#{topic}/publish",
          payload: payload,
          file: upload,
          "doc[a]": upload
        )
      end

      it "publishes the text payload and ignores the upload fields" do
        assert_equal(302, response.status)
        assert_equal(payload, published.raw_payload)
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
      context "when getting explorer/messages/an invalid topic/publish" do
        before { get "explorer/messages/#{invalid}/publish" }

        it { assert_equal(404, response.status) }
      end

      context "when posting explorer/messages/an invalid topic/publish" do
        before { post "explorer/messages/#{invalid}/publish" }

        it { assert_equal(404, response.status) }
      end
    end
  end
end
