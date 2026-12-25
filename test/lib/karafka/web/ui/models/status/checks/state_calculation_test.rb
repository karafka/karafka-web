# frozen_string_literal: true

describe_current do
  let(:check) { described_class.new(context) }

  let(:context) { Karafka::Web::Ui::Models::Status::Context.new }
  let(:current_state) { { dispatched_at: Time.now.to_f } }

  describe "DSL configuration" do
    it { refute(described_class.independent?) }
    it { assert_equal(:materializing_lag, described_class.dependency) }
    it { assert_equal({}, described_class.halted_details) }
  end

  describe "#call" do
    before do
      context.current_state = current_state
    end

    context "when reports topic is subscribed" do
      let(:health_data) do
        {
          consumer_group1: {
            topics: {
              context.topics_consumers_reports => {},
              "other_topic" => {}
            }
          }
        }
      end

      before do
        Karafka::Web::Ui::Models::Health.stubs(:current).with(current_state).returns(health_data)
      end

      it "returns success" do
        result = check.call

        assert_equal(:success, result.status)
      end

      it "caches subscriptions in context" do
        check.call

        assert_includes(context.subscriptions, context.topics_consumers_reports)
      end
    end

    context "when reports topic is not subscribed" do
      let(:health_data) do
        {
          consumer_group1: {
            topics: {
              "other_topic" => {}
            }
          }
        }
      end

      before do
        Karafka::Web::Ui::Models::Health.stubs(:current).with(current_state).returns(health_data)
      end

      it "returns failure" do
        result = check.call

        assert_equal(:failure, result.status)
      end
    end

    context "when subscriptions are already cached" do
      before do
        context.subscriptions = [context.topics_consumers_reports]
        Karafka::Web::Ui::Models::Health.stubs(:current)
      end

      it "does not fetch again" do
        Karafka::Web::Ui::Models::Health.expects(:current).never
        check.call
      end

      it "returns success" do
        result = check.call

        assert_equal(:success, result.status)
      end
    end

    context "when a consumer group appears in the second read of the active processes" do
      # @return [Karafka::Web::Ui::Models::Process] process from a fresh copy of the reports
      #   fixture, reporting only the given consumer group when one is given
      def build_process(group_id = nil)
        report = Fixtures.consumers_reports_json

        if group_id
          consumer_group = report[:consumer_groups].delete(:example_app6_app)
          consumer_group[:id] = group_id
          report[:consumer_groups] = { group_id => consumer_group }
        end

        Karafka::Web::Ui::Models::Process.new(report)
      end

      before do
        Karafka::Web::Ui::Models::Processes
          .stubs(:active)
          .returns([build_process], [build_process, build_process("example_app7_app")])
      end

      it "expect to aggregate only the processes of a single read" do
        result = check.call

        assert_equal(:failure, result.status)
        assert_equal(%w[default test2 visits], context.subscriptions)
      end
    end
  end
end
