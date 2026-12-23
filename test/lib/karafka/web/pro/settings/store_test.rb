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
  let(:config) { Karafka::Web.config }
  let(:settings_topic) { create_topic }
  let(:trails_topic) { create_topic }
  let(:actor) { { remote_ip: "127.0.0.1", user_agent: "test" } }
  let(:settings) { { mcp: { disabled_changing_tools: ["karafka_pause_topic"], messages: { active: false } } } }

  before do
    config.topics.settings.name = settings_topic
    config.topics.trails.name = trails_topic
    config.ui.settings.active = true
  end

  def last_record(topic)
    Karafka::Admin.read_topic(topic, 0, 1).last
  end

  context "when the runtime settings are off" do
    before do
      config.ui.settings.active = false
      Karafka::Admin.expects(:read_topic).never
    end

    it { assert_nil(described_class.current) }
  end

  context "when the topic has no record" do
    it { assert_equal({ version: 0, settings: {} }, described_class.current) }
  end

  context "when the topic does not exist" do
    let(:settings_topic) { generate_topic_name }

    it { assert_same(false, described_class.current) }
  end

  context "when the record is not JSON" do
    before { produce(settings_topic, "{", key: "settings") }

    it { assert_same(false, described_class.current) }
  end

  context "when the record is a tombstone" do
    before { produce(settings_topic, nil, key: "settings") }

    it { assert_same(false, described_class.current) }
  end

  context "when the record has an unknown schema version" do
    before do
      produce(
        settings_topic,
        { schema_version: "3.0.0", version: 1, settings: {} }.to_json,
        key: "settings"
      )
    end

    it { assert_same(false, described_class.current) }
  end

  context "when the record uses the old enabled-tools shape" do
    before do
      produce(
        settings_topic,
        {
          schema_version: "1.0.0",
          version: 1,
          settings: { mcp: { changing_tools: ["karafka_pause_topic"] } }
        }.to_json,
        key: "settings"
      )
    end

    it "expect it not to be read as a disabled list" do
      assert_same(false, described_class.current)
      assert_same(false, described_class.applied)
    end
  end

  context "when the record has invalid tools" do
    before do
      produce(
        settings_topic,
        {
          schema_version: described_class::SCHEMA_VERSION,
          version: 1,
          settings: { mcp: { disabled_changing_tools: "all" } }
        }.to_json,
        key: "settings"
      )
    end

    it { assert_same(false, described_class.current) }
  end

  context "when the record stores the UI settings" do
    let(:ui_settings) do
      {
        commanding: { active: false },
        ui: {
          topics: { management: { active: false } },
          visibility: { internal_topics: true, active_topics_cluster_lags_only: false },
          per_page: 40,
          lso_threshold: 0,
          max_visible_payload_size: 2048
        }
      }
    end

    before do
      produce(
        settings_topic,
        {
          schema_version: described_class::SCHEMA_VERSION,
          version: 1,
          settings: ui_settings
        }.to_json,
        key: "settings"
      )
    end

    it "expect it to be read back" do
      assert_equal(ui_settings, described_class.current[:settings])
    end
  end

  [
    { ui: "x" },
    { ui: { per_page: 0 } },
    { ui: { visibility: { internal_topics: "yes" } } },
    { commanding: { active: "yes" } }
  ].each do |settings|
    context "when the record stores #{settings.inspect}" do
      before do
        produce(
          settings_topic,
          {
            schema_version: described_class::SCHEMA_VERSION,
            version: 1,
            settings: settings
          }.to_json,
          key: "settings"
        )
      end

      it "expect the record to be refused" do
        assert_same(false, described_class.current)
      end
    end
  end

  context "when settings are saved" do
    before { described_class.save(settings, 0, actor) }

    it "expect the document to be read back" do
      document = described_class.current

      assert_equal(1, document[:version])
      assert_equal(settings, document[:settings])
      assert_equal(actor, document[:actor])
      assert_equal("settings", last_record(settings_topic).key)
    end

    it "expect the change to be written to the trails topic" do
      trail = JSON.parse(last_record(trails_topic).raw_payload, symbolize_names: true)

      assert_equal(described_class::TRAIL_SCHEMA_VERSION, trail[:schema_version])
      assert_equal("settings", trail[:source])
      assert_equal("settings.update", trail[:action])
      assert_equal({}, trail[:arguments][:from])
      assert_equal(settings, trail[:arguments][:to])
      assert_equal(actor, trail[:actor])
    end

    it "expect a save based on an older version to be refused" do
      assert_raises(Karafka::Web::Errors::Settings::ConflictError) do
        described_class.save({ mcp: { disabled_changing_tools: [] } }, 0, actor)
      end

      assert_equal(settings, described_class.current[:settings])
    end
  end

  describe "#applied" do
    it "expect the same document as the current one when it can be read" do
      assert_equal(described_class.current, described_class.applied)
    end

    context "when the runtime settings are off" do
      before { config.ui.settings.active = false }

      it { assert_nil(described_class.applied) }
    end

    context "when no valid document was ever read" do
      let(:settings_topic) { generate_topic_name }

      it { assert_same(false, described_class.applied) }
    end

    context "when the topic stops being readable after a save" do
      before do
        described_class.save(settings, 0, actor)
        Karafka::Admin
          .stubs(:read_topic)
          .raises(Rdkafka::RdkafkaError.new(Rdkafka::Bindings::RD_KAFKA_RESP_ERR__TIMED_OUT))
      end

      it "expect the saved document to stay applied" do
        assert_same(false, described_class.current)
        assert_equal(settings, described_class.applied[:settings])
      end

      it "expect nothing to apply after a reset" do
        described_class.reset

        assert_same(false, described_class.applied)
      end
    end
  end

  context "when the settings cannot be read on save" do
    let(:settings_topic) { generate_topic_name }

    it do
      assert_raises(Karafka::Web::Errors::Settings::UnavailableError) do
        described_class.save(settings, 0, actor)
      end
    end
  end

  context "when the trails record cannot be written" do
    before do
      Karafka::Web.producers.fully_acked
        .expects(:produce_sync)
        .with { |message| message[:topic] == trails_topic }
        .raises(WaterDrop::Errors::ProduceError)
    end

    it "expect the trail to be written first and the settings not to be saved" do
      assert_raises(WaterDrop::Errors::ProduceError) do
        described_class.save(settings, 0, actor)
      end

      assert_nil(last_record(settings_topic))
    end
  end

  context "when the document was read less than a minute ago" do
    before { described_class.current }

    it "expect the cached document until the cache is cleared" do
      produce(
        settings_topic,
        { schema_version: described_class::SCHEMA_VERSION, version: 1, settings: settings }.to_json,
        key: "settings"
      )

      assert_equal(0, described_class.current[:version])

      described_class.clear

      assert_equal(1, described_class.current[:version])
    end
  end

  context "when the document was read more than a minute ago" do
    before do
      described_class.current
      now = Process.clock_gettime(Process::CLOCK_MONOTONIC) * 1_000
      described_class.stubs(:monotonic_now).returns(now + 61_000)
    end

    it "expect the topic to be read again" do
      produce(
        settings_topic,
        { schema_version: described_class::SCHEMA_VERSION, version: 1, settings: settings }.to_json,
        key: "settings"
      )

      assert_equal(1, described_class.current[:version])
    end
  end
end
