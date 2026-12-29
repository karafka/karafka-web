# frozen_string_literal: true

describe_current do
  describe ".default" do
    it "returns the configured Web UI producer" do
      producer = Object.new
      Karafka::Web.stubs(:producer).returns(producer)

      assert_equal(producer, described_class.default)
    end
  end

  describe ".acked" do
    context "when the default producer exposes an acked variant" do
      let(:acked) { Object.new }
      let(:default_producer) { stub }

      before do
        default_producer.stubs(:respond_to?).with(:acked).returns(true)
        default_producer.stubs(:acked).returns(acked)
        Karafka::Web.stubs(:producer).returns(default_producer)
      end

      it "returns the acked variant" do
        assert_equal(acked, described_class.acked)
      end
    end

    context "when the default producer has no acked variant" do
      let(:default_producer) { stub }

      before do
        default_producer.stubs(:respond_to?).with(:acked).returns(false)
        Karafka::Web.stubs(:producer).returns(default_producer)
      end

      it "falls back to the default producer" do
        assert_equal(default_producer, described_class.acked)
      end
    end
  end

  describe ".fully_acked" do
    context "when the default producer exposes a fully acked variant" do
      let(:fully_acked) { Object.new }
      let(:default_producer) { stub }

      before do
        default_producer.stubs(:respond_to?).with(:fully_acked).returns(true)
        default_producer.stubs(:fully_acked).returns(fully_acked)
        Karafka::Web.stubs(:producer).returns(default_producer)
      end

      it "returns the fully acked variant" do
        assert_equal(fully_acked, described_class.fully_acked)
      end
    end

    context "when the default producer is a custom producer that is not idempotent" do
      let(:variant) { Object.new }
      let(:default_producer) { stub }

      before do
        default_producer.stubs(:respond_to?).with(:fully_acked).returns(false)
        default_producer.stubs(:idempotent?).returns(false)
        default_producer.stubs(:transactional?).returns(false)
        default_producer.stubs(:variant)
          .with(topic_config: { acks: -1 })
          .returns(variant)
        Karafka::Web.stubs(:producer).returns(default_producer)
      end

      it "returns an acks: all variant of it" do
        assert_equal(variant, described_class.fully_acked)
      end
    end

    context "when the custom default producer is idempotent" do
      let(:default_producer) { stub }

      before do
        default_producer.stubs(:respond_to?).with(:fully_acked).returns(false)
        default_producer.stubs(:idempotent?).returns(true)
        Karafka::Web.stubs(:producer).returns(default_producer)
      end

      it "returns it unchanged, because its acks already are all" do
        default_producer.expects(:variant).never

        assert_equal(default_producer, described_class.fully_acked)
      end
    end

    context "when the custom default producer is transactional" do
      let(:default_producer) { stub }

      before do
        default_producer.stubs(:respond_to?).with(:fully_acked).returns(false)
        default_producer.stubs(:idempotent?).returns(false)
        default_producer.stubs(:transactional?).returns(true)
        Karafka::Web.stubs(:producer).returns(default_producer)
      end

      it "returns it unchanged, because its acks already are all" do
        default_producer.expects(:variant).never

        assert_equal(default_producer, described_class.fully_acked)
      end
    end
  end
end
