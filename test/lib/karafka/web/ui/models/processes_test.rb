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
  end
end
