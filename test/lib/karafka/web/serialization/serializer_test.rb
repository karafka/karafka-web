# frozen_string_literal: true

describe_current do
  let(:data) { { key: "value", nested: { count: 1 } } }
  let(:serialized) { described_class.new.call(data) }

  describe "#call" do
    it "expect to mark the payload as compressed in the headers" do
      assert_equal({ "zlib" => "true" }, serialized[:headers])
    end

    it "expect to deflate the Web::Json representation of the data" do
      assert_equal(
        Karafka::Web::Json.generate(data),
        Zlib::Inflate.inflate(serialized[:payload])
      )
    end

    it "expect the Deserializer to read the produced message back" do
      message = stub(raw_payload: serialized[:payload], headers: serialized[:headers])

      assert_equal(data, Karafka::Web::Serialization::Deserializer.new.call(message))
    end

    it "expect each call to get its own headers hash" do
      refute_same(serialized[:headers], described_class.new.call(data)[:headers])
    end

    context "when Hash#to_json and Array#to_json fail as with ActiveSupport and json 3" do
      before do
        Hash.any_instance.stubs(:to_json).raises(ArgumentError, "unknown keyword: quirks_mode")
        Array.any_instance.stubs(:to_json).raises(ArgumentError, "unknown keyword: quirks_mode")
      end

      it "expect to serialize without using #to_json" do
        assert_equal(
          data,
          JSON.parse(
            Zlib::Inflate.inflate(described_class.new.call(data)[:payload]),
            symbolize_names: true
          )
        )
      end
    end
  end
end
