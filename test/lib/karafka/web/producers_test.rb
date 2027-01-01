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

    context "when the default producer is a custom producer" do
      let(:kafka) { {} }

      let(:custom) do
        WaterDrop::Producer.new do |config|
          config.deliver = false
          config.kafka = { "bootstrap.servers": "127.0.0.1:9092" }.merge(kafka)
        end
      end

      before { Karafka::Web.stubs(:producer).returns(custom) }

      after { custom.close }

      it "returns it unchanged when it sets no acks" do
        assert_same(custom, described_class.acked)
      end

      [0, "0"].each do |value|
        %i[acks request.required.acks].each do |name|
          context "when it sets #{name} to #{value.inspect}" do
            let(:kafka) { { name => value } }

            it "returns an acks: 1 variant of it" do
              acked = described_class.acked

              assert_instance_of(WaterDrop::Producer::Variant, acked)
              assert_equal({ acks: 1 }, acked.topic_config)
              assert_same(custom, acked.producer)
            end
          end
        end
      end

      [1, "1", -1, "all"].each do |value|
        %i[acks request.required.acks].each do |name|
          context "when it sets #{name} to #{value.inspect}" do
            let(:kafka) { { name => value } }

            it "returns it unchanged" do
              assert_same(custom, described_class.acked)
            end
          end
        end
      end

      context "when it is idempotent with acks: 0" do
        let(:kafka) { { "enable.idempotence": true, acks: 0 } }

        it "returns it unchanged, because its acks cannot be altered" do
          assert_same(custom, described_class.acked)
        end
      end

      context "when it is transactional with acks: 0" do
        let(:kafka) { { "transactional.id": "test", acks: 0 } }

        it "returns it unchanged, because its acks cannot be altered" do
          assert_same(custom, described_class.acked)
        end
      end

      context "when it sets acks: 0 after request.required.acks: 1" do
        let(:kafka) { { "request.required.acks": 1, acks: 0 } }

        it "returns an acks: 1 variant, because the last entry wins" do
          assert_instance_of(WaterDrop::Producer::Variant, described_class.acked)
        end
      end

      context "when it sets request.required.acks: 0 after acks: 1" do
        let(:kafka) { { acks: 1, "request.required.acks": 0 } }

        it "returns an acks: 1 variant, because the last entry wins" do
          assert_instance_of(WaterDrop::Producer::Variant, described_class.acked)
        end
      end
    end

    context "when the default producer is a variant of a custom producer" do
      let(:kafka) { { "bootstrap.servers": "127.0.0.1:9092", acks: 0 } }

      let(:variant_config) { {} }

      let(:variant) do
        producer = WaterDrop::Producer.new do |config|
          config.deliver = false
          config.kafka = kafka
        end

        producer.variant(**variant_config)
      end

      before { Karafka::Web.stubs(:producer).returns(variant) }

      after { variant.producer.close }

      context "when its own topic config sets acks: 0" do
        let(:kafka) { { "bootstrap.servers": "127.0.0.1:9092" } }
        let(:variant_config) { { topic_config: { acks: 0 } } }

        it "returns an acks: 1 variant of the producer" do
          acked = described_class.acked

          assert_instance_of(WaterDrop::Producer::Variant, acked)
          assert_equal({ acks: 1 }, acked.topic_config)
        end
      end

      [1, "all"].each do |value|
        context "when its own topic config sets acks: #{value.inspect} on an acks: 0 producer" do
          let(:variant_config) { { topic_config: { acks: value } } }

          it "returns the variant unchanged, so its acks are not downgraded" do
            assert_same(variant, described_class.acked)
          end
        end
      end

      context "when its own topic config sets only other topic settings on an acks: 0 producer" do
        let(:variant_config) { { topic_config: { "message.timeout.ms": 1_000 } } }

        it "returns the variant unchanged, because such a config uses librdkafka defaults" do
          assert_same(variant, described_class.acked)
        end
      end

      context "when it alters only max_wait_timeout on an acks: 0 producer" do
        let(:variant_config) { { max_wait_timeout: 5 } }

        it "returns an acks: 1 variant, because an empty topic config keeps the acks: 0" do
          assert_instance_of(WaterDrop::Producer::Variant, described_class.acked)
        end
      end
    end
  end
end
