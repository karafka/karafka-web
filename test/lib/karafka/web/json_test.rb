# frozen_string_literal: true

describe_current do
  let(:data) { { name: "test", values: [1, 2.5, nil, true] } }

  describe ".generate" do
    it "expect to generate compact JSON" do
      assert_equal('{"name":"test","values":[1,2.5,null,true]}', described_class.generate(data))
    end
  end

  describe ".pretty_generate" do
    it "expect to generate the same JSON as ::JSON.pretty_generate" do
      assert_equal(::JSON.pretty_generate(data), described_class.pretty_generate(data))
    end
  end

  describe ".parse" do
    it "expect to parse JSON with the given options" do
      assert_equal(data, described_class.parse(described_class.generate(data), symbolize_names: true))
    end

    it "expect to parse JSON without options" do
      assert_equal({ "a" => 1 }, described_class.parse('{"a":1}'))
    end

    it "expect to raise its ParserError on invalid JSON" do
      assert_raises(described_class::ParserError) { described_class.parse("invalid") }
    end
  end
end
