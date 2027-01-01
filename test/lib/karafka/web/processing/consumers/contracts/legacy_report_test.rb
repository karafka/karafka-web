# frozen_string_literal: true

describe_current do
  let(:contract) { described_class.new }
  let(:report) { { dispatched_at: Time.now.to_f, process: { id: "shinra:1:1" } } }

  context "when the report has what the registration reads" do
    it { assert(contract.call(report).success?) }
  end

  context "when dispatched_at is missing" do
    before { report.delete(:dispatched_at) }

    it { refute(contract.call(report).success?) }
  end

  context "when the process id is missing" do
    before { report[:process].delete(:id) }

    it { refute(contract.call(report).success?) }
  end

  context "when the process is not a hash" do
    before { report[:process] = "shinra:1:1" }

    it { refute(contract.call(report).success?) }
  end

  [
    [[:dispatched_at], "1690883271"],
    [[:dispatched_at], 0],
    [%i[process id], 1],
    [%i[process id], ""]
  ].each do |path, value|
    context "when #{path.join(".")} is #{value.inspect}" do
      before do
        path[0..-2].reduce(report) { |hash, key| hash[key] }[path.last] = value
      end

      it { assert_equal([path.join(".").to_sym], contract.call(report).errors.keys) }
    end
  end
end
