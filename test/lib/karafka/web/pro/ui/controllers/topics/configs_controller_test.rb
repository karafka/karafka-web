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
  let(:partitions) { 1 }

  describe "#index" do
    context "when trying to read configs of a non-existing topic" do
      before { get "topics/#{generate_topic_name}/config" }

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end

    context "when getting configs of an existing topic" do
      before { get "topics/#{topic}/config" }

      it do
        assert_ok
        assert_body(breadcrumbs)
        refute_body(pagination)
        assert_body("#{topic} Configuration")
        assert_body("max.message.bytes")
        assert_body("retention.ms")
        assert_body("min.insync.replicas")
        assert_body('title="Delete this topic"')
        refute_body("btn btn-error btn-sm btn-disabled")
      end
    end

    context "when a topic config has been set dynamically" do
      before do
        alter_topic_config(topic, "retention.ms", "86400000")

        get "topics/#{topic}/config"
      end

      it "expect to show where each value comes from" do
        assert_ok
        assert_body("Source")
        assert_body("dynamic_topic_config")
        assert_body("default_config")
      end
    end

    context "when topics management is disabled" do
      before do
        Karafka::Web.config.ui.topics.management.active = false

        get "topics/#{topic}/config"
      end

      it "expect the delete and edit buttons to be disabled with the reason" do
        assert_ok
        assert_body('class="btn btn-error btn-sm btn-disabled"')
        assert_body('class="btn btn-info btn-sm btn-disabled"')
        refute_body("/config/cleanup.policy/edit")
        refute_body("#{topic}/delete")
        assert_body('title="Topics management is disabled in the Web UI configuration"')
      end
    end

    context "when the topic is internal and internal topics are hidden" do
      let(:internal_topic) { "__#{generate_topic_name}" }

      before do
        create_topic(topic_name: internal_topic)
        get "topics/#{internal_topic}/config"
      end

      it do
        refute(response.ok?)
        assert_equal(404, status)
      end
    end

    context "when the topic is internal and internal topics are visible" do
      let(:internal_topic) { "__#{generate_topic_name}" }

      before do
        Karafka::Web.config.ui.visibility.stubs(:internal_topics).returns(true)

        create_topic(topic_name: internal_topic)
        get "topics/#{internal_topic}/config"
      end

      it do
        assert_ok
        assert_body(internal_topic)
      end
    end

    context "when sorting the configs" do
      before { get "topics/#{topic}/config?sort=name+desc" }

      it do
        assert_ok
        assert_body("max.message.bytes")
      end
    end

    context "when sorting the configs by source" do
      let(:body) { response.body }

      before { alter_topic_config(topic, "retention.ms", "86400000") }

      context "when ascending" do
        before { get "topics/#{topic}/config?sort=source+asc" }

        it do
          assert_ok
          assert_operator(
            body.rindex("<td>default_config</td>"),
            :<,
            body.index("<td>dynamic_topic_config</td>")
          )
        end
      end

      context "when descending" do
        before { get "topics/#{topic}/config?sort=source+desc" }

        it do
          assert_ok
          assert_operator(
            body.index("<td>dynamic_topic_config</td>"),
            :<,
            body.index("<td>default_config</td>")
          )
        end
      end
    end

    context "when filtering configs by a matching keyword" do
      before { get_filtered("topics/#{topic}/config", "max.message") }

      it do
        assert_ok
        assert_body("max.message.bytes")
        refute_body("No results match your filter")
      end
    end

    context "when filtering configs by a non-matching keyword" do
      before { get_filtered("topics/#{topic}/config", "zzz-no-such-config") }

      it do
        assert_ok
        # The filter emptied the table, so we show the filter-specific empty state instead of a
        # bare header-only table
        assert_body("No results match your filter")
        refute_body("max.message.bytes")
      end
    end

    context "when filtering configs by a keyword with invalid UTF-8 bytes" do
      before { get_filtered("topics/#{topic}/config", (+"\xFF").force_encoding("UTF-8")) }

      it "treats it as no filtering instead of failing" do
        assert_ok
        refute_body("No results match your filter")
        assert_body("max.message.bytes")
      end
    end

    context "when filtering configs by a field with a keyword holding invalid UTF-8 bytes" do
      before { get_filtered("topics/#{topic}/config", "name", (+"\xFF").force_encoding("UTF-8")) }

      it "treats it as no filtering instead of failing" do
        assert_ok
        refute_body("No results match your filter")
        assert_body("max.message.bytes")
      end
    end

    context "when filtering configs by a field holding invalid UTF-8 bytes" do
      before do
        get_filtered(
          "topics/#{topic}/config",
          (+"\xFF").force_encoding("UTF-8"),
          "zzz-no-such-config"
        )
      end

      it "selects no field and filters by the keyword instead of failing" do
        assert_ok
        assert_body("No results match your filter")
      end
    end
  end

  describe "#edit" do
    let(:topic_name) { generate_topic_name }
    let(:setup_topic) { create_topic(topic_name: topic_name) }
    let(:property_name) { "cleanup.policy" }

    context "when topics management feature is enabled" do
      context "when property exists and is editable" do
        before do
          setup_topic
          get "topics/#{topic_name}/config/#{property_name}/edit"
        end

        it "renders edit form with all required elements" do
          assert_ok
          assert_body(breadcrumbs)
          assert_body("Topic #{topic_name} - Edit #{property_name}")
          refute_body(pagination)

          # Form elements and structure
          assert_body('method="post"')
          assert_body('name="_method" value="put"')
          assert_body("Update Property")
          assert_body("Cancel")

          # Warnings and hints
          assert_body("Configuration Update Warning")
          assert_body("Changing topic configurations may affect topic behavior")
          assert_body("Some changes may take time to propagate")
          assert_body("Before Updating This Configuration")
        end
      end

      context "when property does not exist" do
        before do
          setup_topic
          get "topics/#{topic_name}/config/non-existent-property/edit"
        end

        it "returns not found status" do
          assert_equal(404, status)
        end
      end
    end

    context "when topics management feature is not enabled" do
      before do
        Karafka::Web.config.ui.topics.management.active = false
        get "topics/#{topic_name}/config/#{property_name}/edit"
      end

      it "returns unauthorized status" do
        refute(response.ok?)
        assert_equal(403, status)
      end
    end

    context "when topic does not exist" do
      before { get "topics/non-existent-topic/config/cleanup.policy/edit" }

      it "returns not found status" do
        assert_equal(404, status)
      end
    end
  end

  describe "#update" do
    let(:topic_name) { generate_topic_name }
    let(:setup_topic) { create_topic(topic_name: topic_name) }
    let(:property_name) { "max.message.bytes" }
    let(:property_value) { rand(1_000..100_000) }
    let(:default_params) { { property_value: property_value } }
    let(:updated_value) do
      Karafka::Web::Pro::Ui::Models::Cluster::Topic.find(topic_name).configs.find do |config|
        config.name == "max.message.bytes"
      end.value
    end

    context "when topics management feature is enabled" do
      context "when update succeeds" do
        before do
          setup_topic
          put "topics/#{topic_name}/config/#{property_name}", default_params
          sleep(1)
        end

        it "updates config and redirects with success message" do
          assert_equal(302, response.status)
          assert(response.location.end_with?("/topics/#{topic_name}/config"))
          assert_includes(flash[:success], "Topic #{topic_name} property #{property_name}")
          assert_equal(property_value.to_s, updated_value)
        end
      end

      context "when update fails" do
        let(:error_message) { "Invalid value" }
        let(:property_value) { "-1" }

        before do
          setup_topic
          put "topics/#{topic_name}/config/#{property_name}", default_params
        end

        it "renders edit form with error messages" do
          assert_ok
          assert_body("Configuration Update Warning")
          assert_body(error_message)
          assert_body(topic_name)
          assert_body(property_name)
          assert_body(property_value)
        end
      end

      context "when the update fails because of an admin config error" do
        let(:error_message) { "Invalid admin client configuration" }

        before do
          setup_topic
          Karafka::Admin::Configs.stubs(:alter).raises(
            Rdkafka::Config::ConfigError.new(error_message)
          )

          put "topics/#{topic_name}/config/#{property_name}", default_params
        end

        it "renders edit form with error messages instead of failing" do
          assert_ok
          assert_body("Please Correct the Following Errors Before Continuing")
          assert_body(error_message)
          assert_body(topic_name)
          assert_body(property_name)
        end
      end

      context "when the submitted value is empty" do
        let(:property_value) { "" }

        before do
          setup_topic
          put "topics/#{topic_name}/config/#{property_name}", default_params
        end

        it "renders the edit form with a validation error and does not alter" do
          assert_ok
          assert_body("Please Correct the Following Errors")
          assert_body("property_value: must be a non-empty value")
        end
      end

      context "when the submitted value contains invalid UTF-8 bytes" do
        let(:property_value) { (+"1\xFF").force_encoding("UTF-8") }

        before do
          setup_topic
          put "topics/#{topic_name}/config/#{property_name}", default_params
        end

        it "renders the edit form with a validation error and does not alter" do
          assert_ok
          assert_body("Please Correct the Following Errors")
          assert_body("property_value: cannot contain invalid byte sequences")
        end
      end

      context "when the broker rejects a valid non-ASCII value with binary-tagged text" do
        let(:property_value) { "ż" }
        let(:error_message) { "Invalid value: ż" }

        before do
          setup_topic
          # librdkafka builds its error text from C strings, so it comes back binary-tagged
          Karafka::Admin::Configs.stubs(:alter).raises(
            Rdkafka::Config::ConfigError.new(
              error_message.dup.force_encoding(Encoding::ASCII_8BIT)
            )
          )

          put "topics/#{topic_name}/config/#{property_name}", default_params
        end

        it "renders the edit form with the broker error instead of failing" do
          assert_ok
          assert_body("Please Correct the Following Errors")
          assert_body(error_message)
        end
      end

      context "when the broker rejects a valid non-ASCII value with a binary broker message" do
        let(:property_value) { "ż" }
        let(:error_message) { "Invalid value: ż" }

        before do
          setup_topic
          # The real broker rejection of a non-ASCII value is an RdkafkaError (code 40 is
          # `invalid_config`) whose broker_message librdkafka hands back binary-tagged
          Karafka::Admin::Configs.stubs(:alter).raises(
            Rdkafka::RdkafkaError.new(
              40,
              "Alter configs failed",
              broker_message: error_message.dup.force_encoding(Encoding::ASCII_8BIT)
            )
          )

          put "topics/#{topic_name}/config/#{property_name}", default_params
        end

        it "renders the edit form with both error lines instead of failing" do
          assert_ok
          assert_body("Please Correct the Following Errors")
          assert_body("Alter configs failed")
          assert_body(error_message)
        end
      end
    end

    context "when topics management feature is not enabled" do
      before do
        Karafka::Web.config.ui.topics.management.active = false
        put "topics/#{topic_name}/config/#{property_name}", default_params
      end

      it "returns unauthorized status" do
        refute(response.ok?)
        assert_equal(403, status)
      end
    end

    context "when topic does not exist" do
      before { put "topics/non-existent-topic/config/cleanup.policy", default_params }

      it "returns not found status" do
        assert_equal(404, status)
      end
    end

    context "when property does not exist" do
      before do
        setup_topic
        put "topics/#{topic_name}/config/non-existent-property", default_params
      end

      it "returns not found status" do
        assert_equal(404, status)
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
      context "when getting topics/an invalid topic/config" do
        before { get "topics/#{invalid}/config" }

        it { assert_equal(404, response.status) }
      end
    end
  end
end
