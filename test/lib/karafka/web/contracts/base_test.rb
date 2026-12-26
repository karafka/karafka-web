# frozen_string_literal: true

describe_current do
  let(:contract) do
    Class.new(described_class) do
      configure do |config|
        config.error_messages = {
          "name_format" => "has an invalid format",
          "count_format" => "must be digits only"
        }
      end

      # A length limit like the one the topic creation form puts on the topic name: it counts
      # characters, so it only gives the right answer when a valid UTF-8 string keeps its
      # encoding during validation
      required(:name) { |val| val.is_a?(String) && val.length <= 5 }

      # A pattern rule like the ones that raised on invalid byte sequences before the base
      # contract started re-tagging them as binary
      required(:count) { |val| val.is_a?(String) && val.match?(/\A\d+\z/) }
    end.new
  end

  describe "#call" do
    let(:result) { contract.call({ name: "ok", count: "3" }) }

    context "when everything is valid" do
      it { assert(result.success?) }
    end

    context "when a value contains invalid UTF-8 bytes" do
      let(:result) { contract.call({ name: "ok", count: (+"3\xFF").force_encoding("UTF-8") }) }

      it "rejects it with the field error instead of raising" do
        refute(result.success?)
        assert_equal("must be digits only", result.errors[:count])
      end
    end

    context "when one value contains invalid UTF-8 bytes and another holds valid non-ASCII" do
      let(:result) do
        contract.call({ name: "żłółą", count: (+"3\xFF").force_encoding("UTF-8") })
      end

      it "rejects only the invalid one and validates the valid one as UTF-8 text" do
        refute(result.success?)
        assert(result.errors.key?(:count))
        refute(result.errors.key?(:name))
      end
    end

    context "when a validation scope is given" do
      let(:result) { contract.call({ name: "ok", count: "x" }, scope: %w[outer]) }

      it "passes it through so the error paths stay prefixed" do
        refute(result.success?)
        assert(result.errors.key?(:"outer.count"))
      end
    end
  end
end
