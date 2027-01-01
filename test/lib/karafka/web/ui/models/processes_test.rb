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

    context "when all the processes expired in a state that is no longer updated" do
      let(:now) { Time.now.to_f }
      let(:ids) { processes.map(&:id) }

      let(:state) do
        states_topic = create_topic
        Karafka::Web.config.topics.consumers.states.name = states_topic

        state = Fixtures.consumers_states_json
        state[:dispatched_at] = now - 35
        state[:processes].each_value { |details| details[:dispatched_at] = now - 35 }
        produce(states_topic, state.to_json)

        Karafka::Web::Ui::Models::ConsumersState.current!
      end

      let(:report) do
        report = Fixtures.consumers_reports_json
        report[:dispatched_at] = now - 35
        report
      end

      # @param id [String] process id
      # @param age [Integer] how many seconds ago the report was dispatched
      def produce_report(id, age)
        report = Fixtures.consumers_reports_json
        report[:dispatched_at] = now - age
        report[:process][:id] = id
        produce(reports_topic, report.to_json, key: id)
      end

      before do
        produce_report("live:2:2", 7)
        produce_report("live:2:2", 2)
        produce_report("another:3:3", 1)
      end

      it "expect to return only the processes that still report" do
        assert_empty(state.processes)
        assert_equal(%w[another:3:3 live:2:2], ids)
      end

      it "expect to use the most recent report of each process" do
        assert_in_delta(now - 2, processes.last.dispatched_at, 0.01)
      end
    end

    context "when there are no processes in the state and no recent reports" do
      let(:old_reports_topic) { create_topic }

      before do
        state[:processes].clear
        Karafka::Web.config.topics.consumers.reports.name = old_reports_topic
        produce(old_reports_topic, report.to_json, timestamp: Time.now - 60)
      end

      it "expect not to read the reports older than the ttl" do
        assert_empty(processes)
      end
    end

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

    context "when an older report that the migrations cannot process is newer than the registered ones" do
      before do
        state[:processes].delete(:"shinra:2:2")

        state[:processes][:"shinra:1:1"][:offset] =
          produce(reports_topic, report.to_json, key: "shinra:1:1").offset

        # An older-schema report the migrations cannot process: ingest rejects it, but the UI
        # reads the raw one and `LegacyReport` accepts it, so it stays listed as incompatible
        old = Fixtures.consumers_reports_json("v1.4.0")
        old[:dispatched_at] = Time.now.to_f
        old[:process][:id] = "old:1:1"
        old[:consumer_groups] = []

        produce(reports_topic, old.to_json, key: "old:1:1")
      end

      it "expect to list it as an incompatible schema" do
        assert_equal(%w[old:1:1 shinra:1:1], processes.map(&:id))
        refute(processes.first.schema_compatible?)
      end
    end

    ['"x"', "1", "[]", "null"].each do |payload|
      context "when a report above the highest registered offset is #{payload}" do
        before do
          state[:processes].delete(:"shinra:2:2")

          state[:processes][:"shinra:1:1"][:offset] =
            produce(reports_topic, report.to_json, key: "shinra:1:1").offset

          produce(reports_topic, payload, key: "new:1:1")
        end

        it "expect to skip it without crashing" do
          assert_equal(["shinra:1:1"], processes.map(&:id))
        end
      end
    end

    context "when the reports topic was recreated and new reports reuse low offsets" do
      before do
        # The state still holds a dead process at the old high offset while the recreated
        # topic starts from 0 again. One process is already registered in the new topic,
        # the other reported after the recreation and no flush registered it yet
        dead = state[:processes][:"shinra:1:1"].merge(offset: 500)
        live = state[:processes][:"shinra:2:2"]

        live_report = Fixtures.consumers_reports_json
        live_report[:process][:id] = "shinra:2:2"

        live[:offset] = produce(reports_topic, live_report.to_json, key: "shinra:2:2").offset

        state[:processes] = { "dead:9:9": dead, "shinra:2:2": live }

        newer = Fixtures.consumers_reports_json
        newer[:process][:id] = "new:1:1"

        produce(reports_topic, newer.to_json, key: "new:1:1")
      end

      it "expect to show the new process before a flush registers it" do
        assert_equal(%w[new:1:1 shinra:2:2], processes.map(&:id))
      end
    end

    context "when the recreated reports topic passes the old highest registered offset" do
      before do
        # The recreated topic already grew past the offset the dead process holds in the
        # state, so a report sits at that offset and the skip is active again: a process
        # that is new in the recreated topic stays hidden until a flush registers it
        live_report = Fixtures.consumers_reports_json
        live_report[:process][:id] = "live:1:1"

        @live = produce(reports_topic, live_report.to_json, key: "live:1:1").offset

        newer = Fixtures.consumers_reports_json
        newer[:process][:id] = "new:1:1"
        @new = produce(reports_topic, newer.to_json, key: "new:1:1").offset

        3.times { produce(reports_topic, live_report.to_json, key: "live:1:1") }

        now = Time.now.to_f

        state[:processes] = {
          "dead:9:9": { dispatched_at: now, offset: @live + 2 },
          "live:1:1": { dispatched_at: now, offset: @live }
        }
      end

      it "expect to hide the new process until a flush registers it" do
        assert_equal(["live:1:1"], processes.map(&:id))

        state[:processes][:"new:1:1"] = { dispatched_at: Time.now.to_f, offset: @new }

        assert_equal(%w[live:1:1 new:1:1], described_class.all(state).map(&:id))
      end
    end

    context "when an unregistered report below the highest registered one has a clock ahead" do
      before do
        old = Time.now - 3_600

        state[:processes][:"shinra:1:1"][:offset] =
          produce(reports_topic, report.to_json, key: "shinra:1:1", timestamp: old).offset

        # A producer whose clock runs ahead: its report sits between the two registered ones
        # and is newer than the report at the highest registered offset. The skip does not
        # look at timestamps, so it is skipped without reading its payload
        produce(reports_topic, "not json", key: "gap:1:1")

        second = Fixtures.consumers_reports_json
        second[:process][:id] = "shinra:2:2"

        state[:processes][:"shinra:2:2"][:offset] =
          produce(reports_topic, second.to_json, key: "shinra:2:2", timestamp: old).offset

        Karafka::Web::Tracking::Consumers::ReportSchema.expects(:renderable?).never
      end

      it "expect to skip it without reading its payload" do
        assert_equal(["shinra:1:1", "shinra:2:2"], processes.map(&:id))
      end
    end
  end
end
