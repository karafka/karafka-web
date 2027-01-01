# frozen_string_literal: true

describe_current do
  let(:consumer) do
    consumer = described_class.new
    consumer.coordinator = coordinator
    # Define mark_as_consumed since strategy modules are included at runtime
    consumer.define_singleton_method(:mark_as_consumed) { |_message| nil }
    consumer
  end

  let(:messages) { [] }
  let(:coordinator) { build(:processing_coordinator) }
  let(:migrator) { stub }

  let(:state_aggregator) do
    stub
  end

  let(:metrics_aggregator) do
    stub
  end

  let(:schema_manager) { stub }

  let(:state_contract) do
    stub
  end

  let(:metrics_contract) do
    stub
  end

  let(:report_contract) { stub(call: stub(success?: true)) }

  let(:legacy_report_contract) { stub(call: stub(success?: true)) }

  before do
    consumer.stubs(:messages).returns(messages)

    Karafka::Web::Management::Migrator.stubs(:new).returns(migrator)
    migrator.stubs(:call)

    Karafka::Web::Processing::Consumers::SchemaManager.stubs(:new).returns(schema_manager)
    Karafka::Web::Processing::Consumers::Aggregators::State.stubs(:new).returns(state_aggregator)
    Karafka::Web::Processing::Consumers::Aggregators::Metrics.stubs(:new).returns(metrics_aggregator)
    Karafka::Web::Processing::Consumers::Contracts::State.stubs(:new).returns(state_contract)
    Karafka::Web::Processing::Consumers::Contracts::Metrics.stubs(:new).returns(metrics_contract)
    Karafka::Web::Processing::Consumers::Contracts::Report.stubs(:new).returns(report_contract)
    Karafka::Web::Processing::Consumers::Contracts::LegacyReport
      .stubs(:new)
      .returns(legacy_report_contract)

    state_aggregator.stubs(:to_h).returns({})
    metrics_aggregator.stubs(:to_h).returns({})
    state_contract.stubs(:validate!)
    metrics_contract.stubs(:validate!)
    Karafka::Web::States::Publisher.stubs(:publish)
  end

  describe "#consume" do
    context "when messages are empty" do
      it "does not dispatch" do
        Karafka::Web::States::Publisher.expects(:publish).never
        consumer.consume
      end
    end

    context "when consuming consumer type messages" do
      let(:message1) do
        stub(payload: {
               schema_version: "1.5.0",
               type: "consumer",
               process: { id: "process-1" },
               dispatched_at: Time.now.to_f
             },
          offset: 100)
      end

      let(:message2) do
        stub(payload: {
               schema_version: "1.5.0",
               type: "consumer",
               process: { id: "process-2" },
               dispatched_at: Time.now.to_f + 1
             },
          offset: 101)
      end

      let(:messages) { [message1, message2] }

      context "when schema is current" do
        before do
          schema_manager.stubs(:call).returns(:current)
          state_aggregator.stubs(:add)
          state_aggregator.stubs(:add_state)
          state_aggregator.stubs(:stats).returns({})
          metrics_aggregator.stubs(:add_report)
          metrics_aggregator.stubs(:add_stats)
        end

        it "processes messages through aggregators" do
          state_aggregator.stubs(:add)
          metrics_aggregator.stubs(:add_report)

          state_aggregator.expects(:add).with(message1.payload, message1.offset)
          state_aggregator.expects(:add).with(message2.payload, message2.offset)
          metrics_aggregator.expects(:add_report).with(message1.payload)
          metrics_aggregator.expects(:add_report).with(message2.payload)
          consumer.consume
        end

        it "marks last message as consumed on periodic flush" do
          consumer.stubs(:periodic_flush?).returns(true)
          consumer.stubs(:mark_as_consumed)

          consumer.expects(:mark_as_consumed).with(message2)
          consumer.consume
        end
      end

      context "when a report does not pass the ingest contract" do
        let(:errors) { { "process.id": "must be present" } }
        let(:failed) { stub(success?: false, errors: errors) }

        before do
          schema_manager.stubs(:call).returns(:current)
          report_contract.stubs(:call).with(message1.payload).returns(failed)
          state_aggregator.stubs(:add)
          state_aggregator.stubs(:stats).returns({})
          state_aggregator.stubs(:add_rejection)
          metrics_aggregator.stubs(:add_report)
          metrics_aggregator.stubs(:add_stats)
        end

        it "rejects it and keeps processing the other reports" do
          state_aggregator.expects(:add_rejection).with(message1.payload, message1.offset, errors)
          state_aggregator.expects(:add).with(message1.payload, anything).never
          metrics_aggregator.expects(:add_report).with(message1.payload).never
          state_aggregator.expects(:add).with(message2.payload, message2.offset)

          consumer.consume
        end

        it "flushes the rejection" do
          consumer.stubs(:periodic_flush?).returns(true)
          consumer.stubs(:mark_as_consumed)

          Karafka::Web::States::Publisher.expects(:publish)

          consumer.consume
        end
      end

      context "when an older report does not pass the ingest contract after migration" do
        let(:failed) { stub(success?: false, errors: { stats: "must be present" }) }

        before do
          schema_manager.stubs(:call).returns(:older)
          migrator_instance = stub(call: nil)
          Karafka::Web::Processing::Consumers::ReportsMigrator.stubs(:new).returns(migrator_instance)
          legacy_report_contract.stubs(:call).returns(failed)
          state_aggregator.stubs(:add_rejection)
        end

        it "rejects it instead of registering the process" do
          state_aggregator.expects(:add_rejection).twice
          state_aggregator.expects(:add_state).never

          consumer.consume
        end
      end

      context "when an older report cannot be migrated" do
        let(:message1) do
          stub(payload: { schema_version: "1.0.0", type: "consumer", dispatched_at: 1.0 }, offset: 100)
        end

        let(:message2) do
          stub(
            payload: { schema_version: "1.5.0", type: "consumer", consumer_groups: [] },
            offset: 101
          )
        end

        before do
          schema_manager.stubs(:call).returns(:older)
          state_aggregator.stubs(:add_rejection)
        end

        it "rejects it with the real migrator instead of raising" do
          state_aggregator
            .expects(:add_rejection)
            .with(message1.payload, 100, { schema_version: "report cannot be migrated" })
          state_aggregator
            .expects(:add_rejection)
            .with(message2.payload, 101, { schema_version: "report cannot be migrated" })
          state_aggregator.expects(:add_state).never

          consumer.consume
        end
      end

      context "when a report schema version cannot be read" do
        let(:message1) do
          stub(payload: { schema_version: "not a version", type: "consumer" }, offset: 100)
        end

        let(:message2) do
          stub(payload: { schema_version: 2, type: "consumer" }, offset: 101)
        end

        before { state_aggregator.stubs(:add_rejection) }

        it "rejects it without comparing schemas" do
          schema_manager.expects(:call).never
          state_aggregator
            .expects(:add_rejection)
            .with(message1.payload, 100, { schema_version: "is invalid" })
          state_aggregator
            .expects(:add_rejection)
            .with(message2.payload, 101, { schema_version: "is invalid" })

          consumer.consume
        end
      end

      context "when schema is newer" do
        before do
          schema_manager.stubs(:call).returns(:newer)
          schema_manager.stubs(:invalidate!)
        end

        it "raises incompatible schema error" do
          assert_raises(Karafka::Web::Errors::Processing::IncompatibleSchemaError) { consumer.consume }
        end

        it "invalidates schema manager" do
          schema_manager.expects(:invalidate!)

          begin
            consumer.consume
          rescue Karafka::Web::Errors::Processing::IncompatibleSchemaError
            # Expected
          end
        end
      end

      context "when schema is older" do
        before do
          schema_manager.stubs(:call).returns(:older)

          state_aggregator.stubs(:add_state)
        end

        it "only tracks state without full processing" do
          state_aggregator.expects(:add).never
          metrics_aggregator.expects(:add_report).never
          state_aggregator.expects(:add_state).with(message1.payload, message1.offset)
          state_aggregator.expects(:add_state).with(message2.payload, message2.offset)
          consumer.consume
        end

        context "with old schema 1.2.x report using process[:name] instead of process[:id]" do
          let(:old_schema_message) do
            stub(payload: {
                   schema_version: "1.2.9",
                   type: "consumer",
                   process: {
                     name: "old-process:1:1", # Old schema used :name
                     status: "running",
                     started_at: Time.now.to_f
                   },
                   dispatched_at: Time.now.to_f,
                   stats: { busy: 0, enqueued: 0 }
                 },
              offset: 200)
          end

          let(:messages) { [old_schema_message] }

          it "migrates the report and processes it without crashing" do
            state_aggregator.stubs(:add_state)

            consumer.consume
          end

          it "migrates process[:name] to process[:id] before passing to aggregator" do
            captured = nil
            state_aggregator.stubs(:add_state).with { |report, offset|
              captured = [report, offset]
              true
            }

            consumer.consume

            assert(captured, "Expected add_state to have been called")
            report, offset = captured

            assert_equal("old-process:1:1", report[:process][:id])
            refute(report[:process].key?(:name))
            assert_equal(200, offset)
          end

          it "fixes the exact issue from #851 where to_sym was called on nil" do
            # This test ensures that the crash described in issue #851 is fixed:
            # "undefined method 'to_sym' for nil" when processing old reports
            # The migration system should prevent this by renaming :name to :id
            captured = nil
            state_aggregator.stubs(:add_state).with { |report, _offset|
              captured = report
              true
            }

            consumer.consume

            refute_nil(captured)
            refute_nil(captured[:process][:id])
            captured[:process][:id].to_sym
          end
        end
      end
    end

    context "when consuming non-consumer type messages" do
      let(:producer_message) do
        stub(payload: { type: "producer", process: { id: "producer-1" } },
          offset: 100)
      end

      let(:messages) { [producer_message] }

      it "filters out non-consumer messages" do
        schema_manager.stubs(:call).returns(:current)

        state_aggregator.stubs(:add)
        metrics_aggregator.stubs(:add_report)

        state_aggregator.expects(:add).never
        metrics_aggregator.expects(:add_report).never
        consumer.consume
      end
    end

    context "when a message payload is not a hash" do
      let(:messages) { [stub(payload: "x", offset: 100)] }

      it "filters it out without crashing or rejecting" do
        state_aggregator.expects(:add).never
        state_aggregator.expects(:add_rejection).never
        metrics_aggregator.expects(:add_report).never

        consumer.consume
      end
    end

    context "when handling periodic flush" do
      let(:msg) do
        stub(payload: {
               type: "consumer",
               process: { id: "process-1" },
               dispatched_at: Time.now.to_f
             },
          offset: 100)
      end

      let(:messages) { [msg] }

      before do
        schema_manager.stubs(:call).returns(:current)
        state_aggregator.stubs(:add)
        state_aggregator.stubs(:stats).returns({})
        metrics_aggregator.stubs(:add_report)
        metrics_aggregator.stubs(:add_stats)
      end

      it "does not flush when interval has not passed" do
        consumer.stubs(:periodic_flush?).returns(false)
        Karafka::Web::States::Publisher.expects(:publish).never

        consumer.consume
      end

      it "flushes when interval has passed" do
        consumer.stubs(:periodic_flush?).returns(true)
        Karafka::Web::States::Publisher.expects(:publish)

        consumer.consume
      end
    end

    context "when reports are consumed again after a crash between flush and commit" do
      let(:tracking_interval) { Karafka::Web.config.tracking.interval }
      let(:report_messages) { Fixtures.consumers_reports_json[:stats][:total][:messages] }
      let(:messages) { Array.new(2) { |offset| report_message.call(offset) } }

      let(:report_message) do
        ->(offset) { stub(payload: Fixtures.consumers_reports_json, offset: offset, clean!: nil) }
      end

      let(:restarted_consumer) do
        consumer = described_class.new
        consumer.coordinator = coordinator
        consumer.define_singleton_method(:mark_as_consumed) { |_message| nil }
        consumer.stubs(:monotonic_now).returns(1_000.0, 1_000.0 + tracking_interval + 1)
        consumer
      end

      let(:flushed_messages) do
        lambda do
          Karafka::Web.producer.client.flush
          Karafka::Web::States::ConsumersState.current![:stats][:messages]
        end
      end

      before do
        [
          Karafka::Web::Management::Migrator,
          Karafka::Web::Processing::Consumers::SchemaManager,
          Karafka::Web::Processing::Consumers::Aggregators::State,
          Karafka::Web::Processing::Consumers::Aggregators::Metrics,
          Karafka::Web::Processing::Consumers::Contracts::State,
          Karafka::Web::Processing::Consumers::Contracts::Metrics
        ].each { |klass| klass.unstub(:new) }
        Karafka::Web::States::Publisher.unstub(:publish)

        Karafka::Web.config.topics.consumers.reports.name = create_topic
        Karafka::Web.config.topics.consumers.states.name = create_topic
        Karafka::Web.config.topics.consumers.metrics.name = create_topic

        Karafka::Web::Management::Actions::CreateInitialStates.new.call
        wait_for_state_data(require_ui: false)
        Karafka::Web::Management::Actions::MigrateStatesData.new.call
        wait_for_state_data

        consumer.stubs(:monotonic_now).returns(1_000.0, 1_000.0 + tracking_interval + 1)
        consumer.consume
      end

      it "does not count the replayed reports again" do
        flushed = flushed_messages.call

        restarted_consumer.stubs(:messages).returns(messages)
        restarted_consumer.consume

        assert_equal(2 * report_messages, flushed)
        assert_equal(flushed, flushed_messages.call)
      end

      it "counts reports that come after the replayed ones" do
        flushed = flushed_messages.call

        restarted_consumer.stubs(:messages).returns(messages + [report_message.call(2)])
        restarted_consumer.consume

        assert_equal(flushed + report_messages, flushed_messages.call)
      end
    end
  end

  describe "#shutdown" do
    let(:tracking_interval) { Karafka::Web.config.tracking.interval }

    context "when data has been established" do
      let(:msg) do
        stub(payload: {
               type: "consumer",
               process: { id: "process-1" },
               dispatched_at: Time.now.to_f
             },
          offset: 100)
      end

      let(:messages) { [msg] }

      before do
        schema_manager.stubs(:call).returns(:current)
        state_aggregator.stubs(:add)
        state_aggregator.stubs(:stats).returns({})
        metrics_aggregator.stubs(:add_report)
        metrics_aggregator.stubs(:add_stats)
        consumer.stubs(:periodic_flush?).returns(false)
        consumer.stubs(:monotonic_now).returns(1_000.0)

        # Process a message to establish data
        consumer.consume
      end

      it "dispatches final state once every process had one tracking interval to report" do
        consumer.stubs(:monotonic_now).returns(1_000.0 + tracking_interval)
        Karafka::Web::States::Publisher.expects(:publish)

        consumer.shutdown
      end

      it "does not dispatch partial state before every process had time to report" do
        consumer.stubs(:monotonic_now).returns(1_000.0 + tracking_interval - 1)
        Karafka::Web::States::Publisher.expects(:publish).never

        consumer.shutdown
      end
    end

    context "when no data has been established" do
      it "does not dispatch" do
        Karafka::Web::States::Publisher.expects(:publish).never

        consumer.shutdown
      end
    end

    context "when a new instance stops with real aggregators and Kafka" do
      let(:states_topic) { Karafka::Web.config.topics.consumers.states.name = create_topic }
      let(:metrics_topic) { Karafka::Web.config.topics.consumers.metrics.name = create_topic }
      let(:report) { Fixtures.consumers_reports_json }
      let(:messages) { [stub(payload: report, offset: 0, clean!: nil)] }
      let(:processes) { Karafka::Web::States::ConsumersState.current![:processes] }

      before do
        [
          Karafka::Web::Management::Migrator,
          Karafka::Web::Processing::Consumers::SchemaManager,
          Karafka::Web::Processing::Consumers::Aggregators::State,
          Karafka::Web::Processing::Consumers::Aggregators::Metrics,
          Karafka::Web::Processing::Consumers::Contracts::State,
          Karafka::Web::Processing::Consumers::Contracts::Metrics
        ].each { |klass| klass.unstub(:new) }
        Karafka::Web::States::Publisher.unstub(:publish)

        Karafka::Web.config.topics.consumers.reports.name = create_topic
        states_topic
        metrics_topic

        Karafka::Web::Management::Actions::CreateInitialStates.new.call
        wait_for_state_data(require_ui: false)
        Karafka::Web::Management::Actions::MigrateStatesData.new.call
        wait_for_state_data

        consumer.stubs(:monotonic_now).returns(1_000.0)
        consumer.consume
      end

      it "keeps the stored state when it stops within the first tracking interval" do
        consumer.stubs(:monotonic_now).returns(1_000.0 + tracking_interval - 1)
        consumer.shutdown
        Karafka::Web.producer.client.flush

        assert_empty(processes)
      end

      it "stores its state when it stops after the first tracking interval" do
        consumer.stubs(:monotonic_now).returns(1_000.0 + tracking_interval)
        consumer.shutdown
        Karafka::Web.producer.client.flush

        assert_equal([report[:process][:id].to_sym], processes.keys)
      end
    end

    context "when a fresh install gets only rejected reports" do
      let(:states_topic) { Karafka::Web.config.topics.consumers.states.name = create_topic }
      let(:metrics_topic) { Karafka::Web.config.topics.consumers.metrics.name = create_topic }
      let(:report) { Fixtures.consumers_reports_json.merge(process: { id: "go-app:1:1" }) }
      let(:messages) { [stub(payload: report, offset: 0, clean!: nil)] }
      let(:state) { Karafka::Web::States::ConsumersState.current! }

      before do
        [
          Karafka::Web::Management::Migrator,
          Karafka::Web::Processing::Consumers::SchemaManager,
          Karafka::Web::Processing::Consumers::Aggregators::State,
          Karafka::Web::Processing::Consumers::Aggregators::Metrics,
          Karafka::Web::Processing::Consumers::Contracts::State,
          Karafka::Web::Processing::Consumers::Contracts::Metrics,
          Karafka::Web::Processing::Consumers::Contracts::Report
        ].each { |klass| klass.unstub(:new) }
        Karafka::Web::States::Publisher.unstub(:publish)

        Karafka::Web.config.topics.consumers.reports.name = create_topic
        states_topic
        metrics_topic

        Karafka::Web::Management::Actions::CreateInitialStates.new.call
        wait_for_state_data(require_ui: false)
        Karafka::Web::Management::Actions::MigrateStatesData.new.call
        wait_for_state_data
      end

      it "stores the rejection on a periodic flush" do
        consumer.stubs(:monotonic_now).returns(1_000.0, 1_001.0 + tracking_interval)
        consumer.consume
        Karafka::Web.producer.client.flush

        assert_empty(state[:processes])
        assert_equal(["go-app:1:1"], state[:rejected_reports].map { |r| r[:process_id] })
      end

      it "stores the rejection on shutdown" do
        consumer.stubs(:monotonic_now).returns(1_000.0)
        consumer.consume
        consumer.stubs(:monotonic_now).returns(1_000.0 + tracking_interval)
        consumer.shutdown
        Karafka::Web.producer.client.flush

        assert_equal(["go-app:1:1"], state[:rejected_reports].map { |r| r[:process_id] })
      end
    end
  end

  describe "bootstrap process" do
    let(:msg) do
      stub(payload: { type: "consumer", process: { id: "process-1" }, dispatched_at: Time.now.to_f },
        offset: 100)
    end

    let(:messages) { [msg] }

    it "runs migrator on first consume" do
      schema_manager.stubs(:call).returns(:current)
      state_aggregator.stubs(:add)
      state_aggregator.stubs(:stats).returns({})
      metrics_aggregator.stubs(:add_report)
      metrics_aggregator.stubs(:add_stats)
      migrator.stubs(:call)

      migrator.expects(:call).once
      consumer.consume
    end

    it "does not run migrator on subsequent consumes" do
      schema_manager.stubs(:call).returns(:current)
      state_aggregator.stubs(:add)
      state_aggregator.stubs(:stats).returns({})
      metrics_aggregator.stubs(:add_report)
      metrics_aggregator.stubs(:add_stats)
      migrator.stubs(:call)

      migrator.expects(:call).once
      consumer.consume
      consumer.consume
    end

    it "initializes aggregators and contracts" do
      schema_manager.stubs(:call).returns(:current)
      state_aggregator.stubs(:add)
      state_aggregator.stubs(:stats).returns({})
      metrics_aggregator.stubs(:add_report)
      metrics_aggregator.stubs(:add_stats)
      Karafka::Web::Processing::Consumers::SchemaManager.expects(:new).once.returns(schema_manager)
      Karafka::Web::Processing::Consumers::Aggregators::State.expects(:new).once.returns(state_aggregator)
      Karafka::Web::Processing::Consumers::Aggregators::Metrics.expects(:new).once.returns(metrics_aggregator)
      Karafka::Web::Processing::Consumers::Contracts::State.expects(:new).once.returns(state_contract)
      Karafka::Web::Processing::Consumers::Contracts::Metrics.expects(:new).once.returns(metrics_contract)

      consumer.consume
    end

    context "when a new instance gets its first reports" do
      let(:tracking_interval) { Karafka::Web.config.tracking.interval }

      before do
        schema_manager.stubs(:call).returns(:current)
        state_aggregator.stubs(:add)
        state_aggregator.stubs(:stats).returns({})
        metrics_aggregator.stubs(:add_report)
        metrics_aggregator.stubs(:add_stats)
      end

      it "does not flush before every process had one tracking interval to report" do
        consumer.stubs(:monotonic_now).returns(1_000.0, 1_000.0 + tracking_interval - 1)
        Karafka::Web::States::Publisher.expects(:publish).never

        consumer.consume
      end

      it "flushes once one tracking interval has passed" do
        consumer.stubs(:monotonic_now).returns(1_000.0, 1_000.0 + tracking_interval + 1)
        Karafka::Web::States::Publisher.expects(:publish).once

        consumer.consume
      end
    end
  end

  describe "validation" do
    let(:msg) do
      stub(payload: { type: "consumer", process: { id: "process-1" }, dispatched_at: Time.now.to_f },
        offset: 100)
    end

    let(:messages) { [msg] }

    before do
      schema_manager.stubs(:call).returns(:current)
      state_aggregator.stubs(:add)
      state_aggregator.stubs(:stats).returns({})
      metrics_aggregator.stubs(:add_report)
      metrics_aggregator.stubs(:add_stats)
      consumer.stubs(:periodic_flush?).returns(true)
    end

    it "validates state before publishing" do
      state_contract.stubs(:validate!)

      state_contract.expects(:validate!).with(has_entries({}))
      consumer.consume
    end

    it "validates metrics before publishing" do
      metrics_contract.stubs(:validate!)

      metrics_contract.expects(:validate!).with(has_entries({}))
      consumer.consume
    end

    context "when validation fails" do
      before do
        state_contract.stubs(:validate!).raises(Karafka::Web::Errors::ContractError, "Invalid state")
      end

      it "propagates the validation error" do
        error = assert_raises(Karafka::Web::Errors::ContractError) { consumer.consume }
        assert_equal("Invalid state", error.message)
      end
    end
  end
end
