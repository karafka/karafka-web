# frozen_string_literal: true

describe_current do
  let(:check) { described_class.new(context) }
  let(:context) { Karafka::Web::Ui::Models::Status::Context.new }
  let(:topic_name) { "karafka_settings" }
  let(:active) { true }

  describe "DSL configuration" do
    it { refute(described_class.independent?) }
    it { assert_equal(:topics, described_class.dependency) }
  end

  describe "#call" do
    context "when Karafka Pro is not enabled" do
      before { Karafka.stubs(:pro?).returns(false) }

      it "returns success regardless of topic presence" do
        result = check.call

        assert_equal(:success, result.status)
        assert(result.success?)
      end
    end

    context "when Karafka Pro is enabled" do
      before do
        Karafka.stubs(:pro?).returns(true)
        Karafka::Web.config.ui.stubs(:settings).returns(Struct.new(:active).new(active))
        Karafka::Web.config.topics.stubs(:settings).returns(Struct.new(:name).new(topic_name))
      end

      context "when the runtime settings are off" do
        let(:active) { false }

        before { context.cluster_info = Struct.new(:topics).new([]) }

        it "returns success" do
          assert_equal(:success, check.call.status)
        end
      end

      context "when settings topic exists" do
        before do
          context.cluster_info = Struct.new(:topics).new(
            [{ topic_name: topic_name, partition_count: 1, partitions: [{ replica_count: 1 }] }]
          )
        end

        it "returns success with topic details" do
          result = check.call

          assert_equal(:success, result.status)
          assert_equal(topic_name, result.details[:topic_name])
          assert(result.details[:present])
        end
      end

      context "when settings topic does not exist" do
        before { context.cluster_info = Struct.new(:topics).new([]) }

        it "returns warning with topic details" do
          result = check.call

          assert_equal(:warning, result.status)
          assert(result.success?)
          assert_equal(topic_name, result.details[:topic_name])
          refute(result.details[:present])
        end
      end
    end
  end
end
