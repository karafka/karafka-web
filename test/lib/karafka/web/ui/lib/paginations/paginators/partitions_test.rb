# frozen_string_literal: true

describe_current do
  let(:pagination) { described_class.call(partitions_count, page) }

  context "when there is only one partition" do
    let(:partitions_count) { 1 }
    let(:page) { 1 }

    it { assert_equal([0], pagination[0]) }
    it { assert_equal(1, pagination[1]) }
    it { refute(pagination[2]) }
  end

  context "when there are 25 partitions (matching per page)" do
    let(:partitions_count) { 25 }
    let(:page) { 1 }

    it { assert_equal((0..24).to_a, pagination[0]) }
    it { assert_equal(1, pagination[1]) }
    it { refute(pagination[2]) }
  end

  context "when there are 26 partitions and first page" do
    let(:partitions_count) { 26 }
    let(:page) { 1 }

    it { assert_equal((0..12).to_a, pagination[0]) }
    it { assert_equal(1, pagination[1]) }
    it { assert(pagination[2]) }
  end

  context "when there are 26 partitions and second page" do
    let(:partitions_count) { 26 }
    let(:page) { 2 }

    it { assert_equal((13..25).to_a, pagination[0]) }
    it { assert_equal(1, pagination[1]) }
    it { assert(pagination[2]) }
  end

  context "when there are 26 partitions and a third page" do
    let(:partitions_count) { 26 }
    let(:page) { 3 }

    it { assert_equal((0..12).to_a, pagination[0]) }
    it { assert_equal(2, pagination[1]) }
    it { assert(pagination[2]) }
  end

  context "when there are 109 partitions and first page" do
    let(:partitions_count) { 109 }
    let(:page) { 1 }

    it { assert_equal((0..21).to_a, pagination[0]) }
    it { assert_equal(1, pagination[1]) }
    it { assert(pagination[2]) }
  end

  context "when there are 109 partitions and second page" do
    let(:partitions_count) { 109 }
    let(:page) { 2 }

    it { assert_equal((22..43).to_a, pagination[0]) }
    it { assert_equal(1, pagination[1]) }
    it { assert(pagination[2]) }
  end

  context "when there are 109 partitions and a third page" do
    let(:partitions_count) { 109 }
    let(:page) { 3 }

    it { assert_equal((44..65).to_a, pagination[0]) }
    it { assert_equal(1, pagination[1]) }
    it { assert(pagination[2]) }
  end

  describe ".next_page?" do
    let(:next_pages) { (1..7).select { |page| described_class.next_page?(counts, page) } }

    # 30 partitions make two slices: partitions 0-14 on odd pages and 15-29 on even pages
    let(:counts) { Array.new(30, 0) }

    context "when there is no data in any of the partitions" do
      it { assert_equal([], next_pages) }
    end

    context "when only the first slice has data" do
      before { counts[3] = 26 }

      it { assert_equal([1, 2], next_pages) }
    end

    context "when only the last slice has data" do
      before { counts[15] = 1 }

      it { assert_equal([1], next_pages) }
    end

    context "when the first slice runs out of data before the last one" do
      before do
        counts[0] = 5
        counts[29] = 75
      end

      it { assert_equal([1, 2, 3, 4, 5], next_pages) }
    end

    context "when the last slice runs out of data before the first one" do
      before do
        counts[0] = 75
        counts[29] = 5
      end

      it { assert_equal([1, 2, 3, 4], next_pages) }
    end

    context "when the data of a slice is spread and fills exactly one page" do
      before { 25.times { |i| counts[i % 15] += 1 } }

      it { assert_equal([], next_pages) }
    end

    context "when all the partitions fit in one slice" do
      let(:counts) { [0, 20, 31] }

      it { assert_equal([1, 2], next_pages) }
    end
  end
end
