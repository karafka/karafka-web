# frozen_string_literal: true

describe_current do
  let(:state) { Fixtures.consumers_states_json }
  let(:report) { Fixtures.consumers_reports_json }
  let(:reports_topic) { create_topic }

  before do
    Karafka::Web.config.topics.consumers.reports.name = reports_topic
    produce(reports_topic, report.to_json)
  end

  describe "process attributes" do
    let(:process) { Karafka::Web::Ui::Models::Processes.active(state).find { |process| process.id == "shinra:1:1" } }

    it "expect to have valid attributes configured" do
      assert_equal("shinra:1:1", process.id)
      assert_equal(2, process.consumer_groups.size)
      cgs = %w[example_app6_app example_app6_karafka_web]

      assert_equal(cgs, process.consumer_groups.map(&:id))
      assert_equal(1, process.jobs.size)
      assert_in_delta(1_690_883_271.5_342_352, process.jobs.first.updated_at)
      assert_equal(213_731_273, process.lag_stored)
      assert_equal(13, process.lag)
      assert_equal(3, process.subscribed_partitions_count)
      assert(process.subscribed?)
    end
  end

  describe "#schema_compatible?" do
    let(:process) { Karafka::Web::Ui::Models::Processes.active(state).find { |process| process.id == "shinra:1:1" } }

    context "when schema matches the one in memory" do
      it { assert(process.schema_compatible?) }
    end

    context "when schema is newer than the one in memory" do
      before { process[:schema_version] = "#{process[:schema_version]}1" }

      it { refute(process.schema_compatible?) }
    end

    context "when schema is older than the one in memory" do
      before { process[:schema_version] = "0.1" }

      it { refute(process.schema_compatible?) }
    end

    context "when schema is equal without the trailing zero" do
      before { process[:schema_version] = process[:schema_version].sub(/\.0\z/, "") }

      it { refute(process.schema_compatible?) }
    end

    context "when schema is malformed" do
      before { process[:schema_version] = "incompatible_version" }

      it { refute(process.schema_compatible?) }
    end
  end
end
