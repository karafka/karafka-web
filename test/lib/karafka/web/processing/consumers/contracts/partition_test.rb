# frozen_string_literal: true

describe_current do
  let(:contract) { described_class.new }

  let(:partition) do
    {
      id: 3,
      lag: 2,
      lag_d: -1,
      lag_stored: 1,
      lag_stored_d: 0,
      committed_offset: 120,
      stored_offset: 121,
      hi_offset: 122,
      ls_offset: 122,
      ls_offset_fd: 4,
      poll_state_ch: 5,
      fetch_state: "active",
      poll_state: "active"
    }
  end

  context "when partition is valid" do
    it { assert(contract.call(partition).success?) }
  end

  context "when it has extra keys" do
    before { partition.merge!(transactional: false, hi_offset_fd: 0, lo_offset: 0) }

    it { assert(contract.call(partition).success?) }
  end

  %i[
    id
    lag
    lag_d
    lag_stored
    lag_stored_d
    committed_offset
    stored_offset
    hi_offset
    ls_offset
    ls_offset_fd
    poll_state_ch
  ].each do |key|
    context "when #{key} is missing" do
      before { partition.delete(key) }

      it { assert_equal({ key => "must be present" }, contract.call(partition).errors) }
    end

    context "when #{key} is not an integer" do
      before { partition[key] = 2.0 }

      it { assert_equal([key], contract.call(partition).errors.keys) }
    end
  end

  %i[fetch_state poll_state].each do |key|
    context "when #{key} is missing" do
      before { partition.delete(key) }

      it { assert_equal({ key => "must be present" }, contract.call(partition).errors) }
    end

    context "when #{key} is not a string" do
      before { partition[key] = :active }

      it { assert_equal([key], contract.call(partition).errors.keys) }
    end
  end

  context "when lag values are negative" do
    before { partition.merge!(lag: -1, lag_stored: -1) }

    it { assert(contract.call(partition).success?) }
  end

  context "when checking well_formed? on a valid partition" do
    it { assert(described_class.well_formed?(partition)) }
  end

  context "when checking well_formed? with extra keys" do
    before { partition.merge!(transactional: false) }

    it { assert(described_class.well_formed?(partition)) }
  end

  context "when checking well_formed? with a missing key" do
    before { partition.delete(:lag) }

    it { refute(described_class.well_formed?(partition)) }
  end

  context "when checking well_formed? with a wrong integer type" do
    before { partition[:lag] = 2.0 }

    it { refute(described_class.well_formed?(partition)) }
  end

  context "when checking well_formed? with a wrong string type" do
    before { partition[:poll_state] = :active }

    it { refute(described_class.well_formed?(partition)) }
  end

  context "when comparing the rules to the well_formed? field lists" do
    it "expect the rules to cover exactly the checked fields in order" do
      assert_equal(
        described_class::INTEGERS + described_class::STRINGS,
        described_class.rules.map { |rule| rule.path.first }
      )
    end
  end
end
