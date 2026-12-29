# frozen_string_literal: true

describe_current do
  let(:create) do
    described_class.new.call
    # Freshly produced records on newly created topics can be briefly invisible to admin reads
    # due to broker metadata propagation. `require_ui: false` is used because this test does
    # not run migrations, so the pre-migration state would fail the UI read check indefinitely.
    wait_for_state_data(require_ui: false)
  end

  let(:consumers_states_topic) { create_topic }
  let(:consumers_metrics_topic) { create_topic }
  let(:consumers_state) { Karafka::Web::States::ConsumersState.current! }
  let(:consumers_metrics) { Karafka::Web::States::ConsumersMetrics.current! }

  before do
    Karafka::Web.config.topics.consumers.states.name = consumers_states_topic
    Karafka::Web.config.topics.consumers.metrics.name = consumers_metrics_topic
  end

  context "when the consumers state already exists" do
    before { produce(consumers_states_topic, Fixtures.consumers_states_file) }

    it "expect not to overwrite it" do
      create

      assert_in_delta(2_690_818_670.782_473, consumers_state[:dispatched_at])
    end
  end

  context "when the consumers state is missing" do
    let(:initial_state) { { schema_version: "0.0.0" } }

    it "expect to create it with appropriate values" do
      create

      assert_equal(initial_state, consumers_state)
    end
  end

  context "when the consumers metrics already exists" do
    before { produce(consumers_metrics_topic, Fixtures.consumers_metrics_file) }

    it "expect not to overwrite it" do
      create

      assert_in_delta(1_690_817_198.082_236, consumers_metrics[:dispatched_at])
    end
  end

  context "when the consumers metrics is missing" do
    let(:initial_state) { { schema_version: "0.0.0" } }

    it "expect to create it with appropriate values" do
      create

      assert_equal(initial_state, consumers_metrics)
    end
  end

  context "when both states are missing" do
    let(:fully_acked_producer) { stub }

    before { Karafka::Web.producers.stubs(:fully_acked).returns(fully_acked_producer) }

    it "expect to write them with the fully acknowledged producer" do
      fully_acked_producer.expects(:produce_sync).with(has_entries(topic: consumers_states_topic))
      fully_acked_producer.expects(:produce_sync).with(has_entries(topic: consumers_metrics_topic))

      described_class.new.call
    end
  end
end
