# frozen_string_literal: true

describe_current do
  let(:state_aggregator) { described_class.new(schema_manager) }

  let(:schema_manager) { Karafka::Web::Processing::Consumers::SchemaManager.new }
  let(:reports_topic) { Karafka::Web.config.topics.consumers.reports.name = create_topic }
  let(:metrics_topic) { Karafka::Web.config.topics.consumers.metrics.name = create_topic }
  let(:states_topic) { Karafka::Web.config.topics.consumers.states.name = create_topic }

  before do
    reports_topic
    metrics_topic
    states_topic

    Karafka::Web::Management::Actions::CreateInitialStates.new.call
    wait_for_state_data(require_ui: false)
    Karafka::Web::Management::Actions::MigrateStatesData.new.call
    wait_for_state_data
  end

  describe "#add_rejection" do
    let(:report) { { process: { id: "process-1234" }, dispatched_at: Time.now.to_f } }
    let(:errors) { { "process.status": "must be present" } }

    it "records the rejection in the state" do
      state_aggregator.add_rejection(report, 100, errors)
      rejection = state_aggregator.to_h[:rejected_reports].last

      assert_equal("process-1234", rejection[:process_id])
      assert_equal(100, rejection[:offset])
      assert_equal({ "process.status" => "must be present" }, rejection[:errors])
    end

    it "keeps only the first errors of a report with many invalid partitions" do
      invalid = Fixtures.consumers_reports_json
      topic = invalid[:consumer_groups].values.first[:subscription_groups].values.first[:topics]
        .values.first
      partition = topic[:partitions].values.first.except(:lag, :poll_state)
      topic[:partitions] = 100.times.to_h { |i| [i.to_s.to_sym, partition.merge(id: i)] }

      errors = Karafka::Web::Processing::Consumers::Contracts::Report.new.call(invalid).errors
      state_aggregator.add_rejection(invalid, 100, errors)
      rejection = state_aggregator.to_h[:rejected_reports].last

      assert_equal(200, rejection[:errors_count])
      assert_equal(10, rejection[:errors].size)
      assert(rejection[:errors].keys.first.end_with?("partitions.0.lag"))
    end

    it "records a rejection without a readable process id" do
      state_aggregator.add_rejection({ process: "broken" }, 100, errors)

      assert_nil(state_aggregator.to_h[:rejected_reports].last[:process_id])
    end

    it "keeps only the most recent rejections" do
      12.times { |offset| state_aggregator.add_rejection(report, offset, errors) }
      rejections = state_aggregator.to_h[:rejected_reports]

      assert_equal(10, rejections.size)
      assert_equal(2, rejections.first[:offset])
    end

    it "does not record the same rejection twice" do
      state_aggregator.stubs(:float_now).returns(1_000.0)
      state_aggregator.add_rejection(report, 100, errors)
      state_aggregator.stubs(:float_now).returns(1_001.0)
      state_aggregator.add_rejection(report, 100, errors)
      rejections = state_aggregator.to_h[:rejected_reports]

      assert_equal(1, rejections.size)
      assert_in_delta(1_000.0, rejections.first[:rejected_at])
    end

    it "records a rejection at a stored offset when the report time differs" do
      state_aggregator.add_rejection(report, 100, errors)
      newer = report.merge(dispatched_at: report[:dispatched_at] + 60)
      state_aggregator.add_rejection(newer, 100, errors)

      assert_equal(2, state_aggregator.to_h[:rejected_reports].size)
    end

    it "records a rejection below a stored offset when the report time is newer" do
      state_aggregator.add_rejection(report, 100, errors)
      recreated = report.merge(dispatched_at: report[:dispatched_at] + 60)
      state_aggregator.add_rejection(recreated, 99, errors)

      assert_equal(2, state_aggregator.to_h[:rejected_reports].size)
    end

    it "records a rejection with a non numeric report time without it" do
      state_aggregator.add_rejection(report.merge(dispatched_at: "x"), 100, errors)

      assert_nil(state_aggregator.to_h[:rejected_reports].last[:dispatched_at])
    end

    it "does not record the replay of a rejection without a report time twice" do
      state_aggregator.add_rejection(report.merge(dispatched_at: "x"), 100, errors)
      state_aggregator.add_rejection(report.merge(dispatched_at: "x"), 100, errors)

      assert_equal(1, state_aggregator.to_h[:rejected_reports].size)
    end

    it "does not record replayed rejections evicted from the kept slots again" do
      state_aggregator.stubs(:float_now).returns(1_000.0)
      replayed = 12.times.map do |i|
        [report.merge(dispatched_at: report[:dispatched_at] + i), 100 + i]
      end
      replayed.each { |rejection, offset| state_aggregator.add_rejection(rejection, offset, errors) }
      stored = state_aggregator.to_h[:rejected_reports].map(&:dup)
      replayed.each { |rejection, offset| state_aggregator.add_rejection(rejection, offset, errors) }

      assert_equal(stored, state_aggregator.to_h[:rejected_reports])
    end

    it "records the time of the rejection" do
      state_aggregator.stubs(:float_now).returns(1_000.0)
      state_aggregator.add_rejection(report, 100, errors)

      assert_in_delta(1_000.0, state_aggregator.to_h[:rejected_reports].last[:rejected_at])
    end

    it "keeps rejections not older than the ttl" do
      ttl = Karafka::Web.config.ttl / 1_000.0
      state_aggregator.stubs(:float_now).returns(1_000.0)
      state_aggregator.add_rejection(report, 100, errors)
      state_aggregator.stubs(:float_now).returns(1_000.0 + ttl)

      assert_equal(1, state_aggregator.to_h[:rejected_reports].size)
    end

    it "drops rejections older than the ttl" do
      ttl = Karafka::Web.config.ttl / 1_000.0
      state_aggregator.stubs(:float_now).returns(1_000.0)
      state_aggregator.add_rejection(report, 100, errors)
      state_aggregator.stubs(:float_now).returns(1_000.0 + ttl + 1)

      assert_empty(state_aggregator.to_h[:rejected_reports])
    end

    it "produces a state that passes the state contract" do
      state_aggregator.add_rejection(report, 100, errors)

      Karafka::Web::Processing::Consumers::Contracts::State.new.validate!(state_aggregator.to_h)
    end
  end

  describe "#add_state" do
    context "when process id is a string" do
      let(:report) do
        {
          process: {
            id: "process-1234",
            status: "running"
          },
          dispatched_at: Time.now.to_f
        }
      end

      it "converts process id to symbol as key" do
        state_aggregator.add_state(report, 100)
        state = state_aggregator.to_h

        assert_includes(state[:processes].keys, :"process-1234")
        assert_equal(100, state[:processes][:"process-1234"][:offset])
        assert_equal(report[:dispatched_at], state[:processes][:"process-1234"][:dispatched_at])
      end

      it "allows updating existing process with string id" do
        # First add
        state_aggregator.add_state(report, 100)

        # Update with new offset
        updated_report = report.dup
        updated_report[:dispatched_at] = Time.now.to_f + 10
        state_aggregator.add_state(updated_report, 200)

        state = state_aggregator.to_h
        process = state[:processes][:"process-1234"]

        assert_equal(200, process[:offset])
        assert_equal(updated_report[:dispatched_at], process[:dispatched_at])
      end
    end

    context "when process id is already a symbol" do
      let(:report) do
        {
          process: {
            id: :"process-5678",
            status: "running"
          },
          dispatched_at: Time.now.to_f
        }
      end

      it "keeps process id as symbol" do
        state_aggregator.add_state(report, 300)
        state = state_aggregator.to_h

        assert_includes(state[:processes].keys, :"process-5678")
        assert_equal(300, state[:processes][:"process-5678"][:offset])
      end
    end

    context "when updating state from deserialized data" do
      let(:initial_report) do
        {
          process: {
            id: "process-abc",
            status: "running"
          },
          dispatched_at: Time.now.to_f - 100
        }
      end

      let(:new_report) do
        {
          process: {
            id: "process-abc",
            status: "running"
          },
          dispatched_at: Time.now.to_f
        }
      end

      before do
        # Simulate existing state with symbolized keys
        state_aggregator.add_state(initial_report, 50)
      end

      it "correctly updates existing process when keys are already symbols" do
        # This tests the scenario described in the comment where we have
        # deserialized state with symbol keys and need to update it
        state_aggregator.add_state(new_report, 150)

        state = state_aggregator.to_h
        # Should have only one process, not two
        assert_equal(1, state[:processes].keys.size)
        assert_equal(150, state[:processes][:"process-abc"][:offset])
        assert_equal(new_report[:dispatched_at], state[:processes][:"process-abc"][:dispatched_at])
      end
    end

    context "with multiple processes" do
      let(:process1_report) do
        {
          process: {
            id: "worker-1",
            status: "running"
          },
          dispatched_at: Time.now.to_f - 10
        }
      end

      let(:process2_report) do
        {
          process: {
            id: "worker-2",
            status: "running"
          },
          dispatched_at: Time.now.to_f - 5
        }
      end

      it "maintains separate entries for different processes" do
        state_aggregator.add_state(process1_report, 10)
        state_aggregator.add_state(process2_report, 20)

        state = state_aggregator.to_h

        assert_equal([:"worker-1", :"worker-2"].sort, state[:processes].keys.sort)

        assert_equal(10, state[:processes][:"worker-1"][:offset])
        assert_equal(20, state[:processes][:"worker-2"][:offset])
      end
    end
  end

  describe "#add" do
    context "when adding a complete report with string process id" do
      let(:report) do
        data = Fixtures.consumers_reports_json("multi_partition/v1.4.1_process_1")
        data[:dispatched_at] = Time.now.to_f
        # Ensure the process id is a string to test the conversion
        data[:process][:id] = data[:process][:id].to_s
        data
      end

      it "processes the report correctly with symbolized process id" do
        state_aggregator.add(report, 42)
        state = state_aggregator.to_h

        process_id = report[:process][:id].to_sym

        assert_includes(state[:processes].keys, process_id)
        assert_equal(42, state[:processes][process_id][:offset])
      end

      it "increments total counters" do
        initial_state = state_aggregator.to_h
        initial_total = initial_state[:stats][:messages] || 0

        state_aggregator.add(report, 42)

        new_state = state_aggregator.to_h
        new_total = new_state[:stats][:messages]

        assert(new_total > initial_total)
      end

      it "updates stats correctly" do
        state_aggregator.add(report, 42)
        stats = state_aggregator.stats

        assert_kind_of(Hash, stats)
        assert_equal(1, stats[:processes])
        assert(stats[:busy] >= 0)
        assert(stats[:enqueued] >= 0)
      end
    end

    context "when reports of a process are consumed again" do
      let(:report) do
        data = Fixtures.consumers_reports_json("multi_partition/v1.4.1_process_1")
        data[:dispatched_at] = Time.now.to_f
        data
      end

      let(:report_messages) { report[:stats][:total][:messages] }
      let(:initial_messages) { state_aggregator.stats[:messages] || 0 }

      before do
        initial_messages
        state_aggregator.add(report, 42)
        state_aggregator.add(report, 43)
      end

      it "does not count them again" do
        state_aggregator.add(report, 42)
        state_aggregator.add(report, 43)

        assert_equal(initial_messages + (2 * report_messages), state_aggregator.stats[:messages])
        assert_equal(43, state_aggregator.to_h[:processes][report[:process][:id].to_sym][:offset])
      end

      it "counts the next report" do
        state_aggregator.add(report, 42)
        state_aggregator.add(report, 44)

        assert_equal(initial_messages + (3 * report_messages), state_aggregator.stats[:messages])
      end
    end
  end

  describe "waiting jobs aggregation" do
    # Regression coverage for the dashboard "Pending" counter being undercounted.
    # Counters#pending is `enqueued + waiting`, but the state aggregator never summed
    # `waiting` from incoming reports, so the materialized state always reported
    # `stats[:waiting] == 0` and Pending silently ignored jobs sitting in the
    # scheduler (advanced/recurring/scheduled-message schedulers).
    def report_with_waiting(waiting:, process_id:)
      data = Fixtures.consumers_reports_json("multi_partition/v1.4.1_process_1")
      data[:dispatched_at] = Time.now.to_f
      data[:process][:id] = process_id
      data[:stats][:waiting] = waiting
      data
    end

    it "sums waiting jobs from a single report into the aggregated stats" do
      state_aggregator.add(report_with_waiting(waiting: 7, process_id: "process-1"), 42)

      assert_equal(7, state_aggregator.stats[:waiting])
    end

    it "sums waiting jobs across multiple active reports" do
      state_aggregator.add(report_with_waiting(waiting: 7, process_id: "process-1"), 42)
      state_aggregator.add(report_with_waiting(waiting: 5, process_id: "process-2"), 43)

      assert_equal(12, state_aggregator.stats[:waiting])
    end

    it "resets waiting to zero when reports carry no waiting jobs" do
      state_aggregator.add(report_with_waiting(waiting: 0, process_id: "process-1"), 42)

      assert_equal(0, state_aggregator.stats[:waiting])
    end
  end

  describe "#to_h and #stats" do
    it "includes schema version" do
      state = state_aggregator.to_h

      assert_equal("1.4.0", state[:schema_version])
    end

    it "includes dispatched_at timestamp" do
      state = state_aggregator.to_h

      assert_kind_of(Float, state[:dispatched_at])
      assert(state[:dispatched_at] > 0)
    end

    it "includes schema state" do
      state = state_aggregator.to_h

      assert_kind_of(String, state[:schema_state])
    end

    it "returns a copy of the stats" do
      stats1 = state_aggregator.stats
      stats2 = state_aggregator.stats

      assert_equal(stats2, stats1)
      refute_same(stats2, stats1)
    end
  end
end
