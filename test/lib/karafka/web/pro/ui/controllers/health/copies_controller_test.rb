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
  let(:consumer_group_id) { SecureRandom.uuid }
  let(:target_id) { "target-#{consumer_group_id}" }
  let(:policy) { Karafka::Web.config.ui.policies.consumer_groups }

  def committed(group_id)
    Karafka::Admin.read_committed_offsets(group_id).fetch(group_id)
  end

  def exists?(group_id)
    Karafka::Admin.list_consumer_groups.any? { |group| group[:group_id] == group_id }
  end

  before do
    produce_many(topic, Array.new(10) { |i| i.to_s })
    Karafka::Admin.seek_consumer_group(consumer_group_id, { topic => { 0 => 3, 1 => 4 } })
  end

  %w[copy rename].each do |action|
    describe "#{action} form" do
      let(:path) { "health/consumer_groups/#{consumer_group_id}/#{action}" }

      context "when not allowed by the default policy" do
        before { get path }

        it { assert_equal(403, response.status) }
      end

      context "when allowed" do
        before do
          policy.stubs(:"#{action}?").returns(true)
          get path
        end

        it "shows the target form" do
          assert_ok
          assert_body(%(action="/#{path}"))
          assert_body('name="target"')
        end
      end

      context "when allowed but the consumer group does not exist" do
        before do
          policy.stubs(:"#{action}?").returns(true)
          get "health/consumer_groups/#{SecureRandom.uuid}/#{action}"
        end

        it { assert_equal(404, response.status) }
      end

      context "when submitted without permission" do
        before { post path, target: target_id }

        it "changes nothing" do
          assert_equal(403, response.status)
          refute(exists?(target_id))
        end
      end

      context "when submitted with the same target" do
        before do
          policy.stubs(:"#{action}?").returns(true)
          post path, target: consumer_group_id
        end

        it do
          assert_ok
          assert_body("Target consumer group needs to be different from this one")
        end
      end

      context "when Kafka rejects it because a consumer group has members" do
        before do
          policy.stubs(:"#{action}?").returns(true)
          Karafka::Admin
            .stubs(:"#{action}_consumer_group")
            .raises(Karafka::Errors::ConsumerGroupNotEmptyError, target_id)

          post path, target: target_id
        end

        it do
          assert_ok
          assert_body("Consumer group #{target_id} has members")
        end
      end

      context "when it fails because of an rdkafka error" do
        before do
          policy.stubs(:"#{action}?").returns(true)
          Karafka::Admin
            .stubs(:"#{action}_consumer_group")
            .raises(Rdkafka::RdkafkaError.new(Rdkafka::Bindings::RD_KAFKA_RESP_ERR__TIMED_OUT))

          post path, target: target_id
        end

        it { assert_ok }
      end
    end
  end

  describe "copying" do
    before do
      policy.stubs(:copy?).returns(true)
      post "health/consumer_groups/#{consumer_group_id}/copy", target: target_id
    end

    it "copies the offsets, keeps the source and redirects to the target" do
      assert_equal(302, response.status)
      assert(response.location.end_with?("/health/consumer_groups/#{target_id}/offsets"))
      assert_includes(flash[:success], "has been copied to")
      assert_equal({ topic => { 0 => 3, 1 => 4 } }, committed(target_id))
      assert_equal({ topic => { 0 => 3, 1 => 4 } }, committed(consumer_group_id))
    end
  end

  describe "renaming" do
    before do
      policy.stubs(:rename?).returns(true)
      post "health/consumer_groups/#{consumer_group_id}/rename", target: target_id
    end

    it "moves the offsets and deletes the source" do
      assert_equal(302, response.status)
      assert_includes(flash[:success], "has been renamed to")
      assert_equal({ topic => { 0 => 3, 1 => 4 } }, committed(target_id))
      refute(exists?(consumer_group_id))
    end
  end

  %w[copy rename].each do |action|
    describe "#{action} of a consumer group without committed offsets" do
      before do
        policy.stubs(:"#{action}?").returns(true)
        Karafka::Admin.delete_consumer_group_offsets(consumer_group_id, [topic])

        post "health/consumer_groups/#{consumer_group_id}/#{action}", target: target_id
      end

      it "reports that nothing was done" do
        assert_ok
        assert_body("This consumer group has no committed offsets")
        refute(exists?(target_id))
        assert(exists?(consumer_group_id))
      end
    end
  end

  describe "copying a consumer group with members" do
    let(:consumer) do
      Rdkafka::Config.new(
        Karafka::App.config.kafka.merge(
          "group.id": consumer_group_id,
          "client.id": "copies-controller-test",
          "enable.auto.commit": false
        )
      ).consumer
    end

    before do
      policy.stubs(:copy?).returns(true)
      consumer.subscribe(topic)

      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 30

      while consumer.assignment.empty?
        raise "no assignment" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

        consumer.poll(100)
      end

      post "health/consumer_groups/#{consumer_group_id}/copy", target: target_id
    end

    after { consumer.close }

    it "copies its offsets to the target" do
      assert_equal(302, response.status)
      assert_equal({ topic => { 0 => 3, 1 => 4 } }, committed(target_id))
    end
  end
end
