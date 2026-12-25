# frozen_string_literal: true

describe_current do
  let(:state) { Fixtures.consumers_states_json }
  let(:report) { Fixtures.consumers_reports_json }
  let(:reports_topic) { create_topic }

  before do
    Karafka::Web.config.topics.consumers.reports.name = reports_topic
    produce(reports_topic, report.to_json)
  end

  describe "#active" do
    let(:processes) { described_class.active(state) }

    context "when the requested processes from states do not exist" do
      before { state[:processes][:"shinra:1:1"][:offset] = 1_000 }

      it { assert_empty(processes) }
    end

    context "when requested processes are too old" do
      let(:report) do
        report = Fixtures.consumers_reports_json
        report[:dispatched_at] = 1_690_883_271
        report
      end

      it { assert_empty(processes) }
    end

    context "when requested processes are active" do
      it { refute_empty(processes) }
    end

    context "when there is a requested process with incompatible schema" do
      let(:report) do
        report = Fixtures.consumers_reports_json
        report[:schema_version] = "0.1"
        report
      end

      it "expect not to include them" do
        assert_empty(processes)
      end
    end

    context "when processes report different schema versions" do
      let(:older_report) do
        report = Fixtures.consumers_reports_json
        report[:schema_version] = "1.7.0"
        report[:process][:id] = "older:1:1"
        report
      end

      let(:newer_report) do
        report = Fixtures.consumers_reports_json
        report[:schema_version] = "111.1.0"
        report[:process][:id] = "newer:1:1"
        report
      end

      before do
        # Skip the keyless report produced for the single-process cases
        state[:processes].each_value { |process| process[:offset] = 1 }

        produce(reports_topic, older_report.to_json, key: "older:1:1")
        produce(reports_topic, report.to_json, key: "shinra:1:1")
        produce(reports_topic, newer_report.to_json, key: "newer:1:1")
      end

      it "expect to include only the current-schema process" do
        assert_equal(["shinra:1:1"], processes.map(&:id))
      end
    end
  end

  describe "#all" do
    let(:processes) { described_class.all(state) }

    context "when the requested processes from states do not exist" do
      before { state[:processes][:"shinra:1:1"][:offset] = 1_000 }

      it { assert_empty(processes) }
    end

    context "when requested processes are too old" do
      let(:report) do
        report = Fixtures.consumers_reports_json
        report[:dispatched_at] = 1_690_883_271
        report
      end

      it { assert_empty(processes) }
    end

    context "when requested processes are alive" do
      it { refute_empty(processes) }
    end

    context "when there is a requested process with incompatible schema" do
      let(:report) do
        report = Fixtures.consumers_reports_json
        report[:schema_version] = "0.1"
        report
      end

      it "expect to include them" do
        refute_empty(processes)
      end
    end

    context "when processes report different schema versions" do
      let(:older_report) do
        report = Fixtures.consumers_reports_json
        report[:schema_version] = "1.7.0"
        report[:process][:id] = "older:1:1"
        report
      end

      let(:newer_report) do
        report = Fixtures.consumers_reports_json
        report[:schema_version] = "111.1.0"
        report[:process][:id] = "newer:1:1"
        report
      end

      before do
        # Skip the keyless report produced for the single-process cases
        state[:processes].each_value { |process| process[:offset] = 1 }

        produce(reports_topic, older_report.to_json, key: "older:1:1")
        produce(reports_topic, report.to_json, key: "shinra:1:1")
        produce(reports_topic, newer_report.to_json, key: "newer:1:1")
      end

      it "expect to include them all sorted by id" do
        assert_equal(["newer:1:1", "older:1:1", "shinra:1:1"], processes.map(&:id))
      end
    end

    context "when the newest report of a process is the one ingest registered" do
      before do
        # Skip the keyless report produced at offset 0
        state[:processes].each_value { |process| process[:offset] = 0 }

        state[:processes][:"shinra:1:1"][:offset] =
          produce(reports_topic, report.to_json, key: "shinra:1:1").offset

        Karafka::Web::Tracking::Consumers::ReportSchema.stubs(:renderable?).returns(false)
      end

      it "expect to include it without revalidating" do
        assert_equal(["shinra:1:1"], processes.map(&:id))
      end
    end

    context "when the newest report of a process is newer than the registered offset" do
      before do
        # Skip the keyless report produced at offset 0
        state[:processes].each_value { |process| process[:offset] = 0 }

        produce(reports_topic, report.to_json, key: "shinra:1:1")

        Karafka::Web::Tracking::Consumers::ReportSchema.stubs(:renderable?).returns(false)
      end

      it "expect to validate it" do
        assert_empty(processes)
      end
    end

    context "when the registered report of a process uses an older schema" do
      before do
        report = Fixtures.consumers_reports_json
        report[:schema_version] = "1.7.0"

        # Skip the keyless report produced at offset 0
        state[:processes].each_value { |process| process[:offset] = 0 }

        state[:processes][:"shinra:1:1"][:offset] =
          produce(reports_topic, report.to_json, key: "shinra:1:1").offset

        Karafka::Web::Tracking::Consumers::ReportSchema.stubs(:renderable?).returns(false)
      end

      it "expect to validate the raw report" do
        assert_empty(processes)
      end
    end

    context "when a report at or below the highest registered offset is not registered" do
      before do
        state[:processes][:"shinra:1:1"][:offset] =
          produce(reports_topic, report.to_json, key: "shinra:1:1").offset

        # A report ingest already passed on, sitting between the two registered offsets. It is
        # not even valid json, so the test fails if anything reads its payload
        produce(reports_topic, "not json", key: "gap:1:1")

        second = Fixtures.consumers_reports_json
        second[:process][:id] = "shinra:2:2"

        state[:processes][:"shinra:2:2"][:offset] =
          produce(reports_topic, second.to_json, key: "shinra:2:2").offset

        Karafka::Web::Tracking::Consumers::ReportSchema.expects(:renderable?).never
      end

      it "expect to skip it without reading its payload" do
        assert_equal(["shinra:1:1", "shinra:2:2"], processes.map(&:id))
      end
    end

    context "when a report is above the highest registered offset" do
      before do
        state[:processes].delete(:"shinra:2:2")

        state[:processes][:"shinra:1:1"][:offset] =
          produce(reports_topic, report.to_json, key: "shinra:1:1").offset

        produce(reports_topic, report.to_json, key: "new:1:1")

        Karafka::Web::Tracking::Consumers::ReportSchema.expects(:renderable?).returns(false)
      end

      it "expect to validate it" do
        assert_equal(["shinra:1:1"], processes.map(&:id))
      end
    end

    context "when a report above the highest registered offset is not a hash" do
      before do
        state[:processes].delete(:"shinra:2:2")

        state[:processes][:"shinra:1:1"][:offset] =
          produce(reports_topic, report.to_json, key: "shinra:1:1").offset

        produce(reports_topic, '"x"', key: "new:1:1")
      end

      it "expect to skip it without crashing" do
        assert_equal(["shinra:1:1"], processes.map(&:id))
      end
    end
  end
end
