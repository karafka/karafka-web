# frozen_string_literal: true

describe_current do
  let(:contract) { described_class.new }

  let(:partition) do
    {
      id: 0,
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

  let(:topic) do
    {
      name: "orders",
      partitions_cnt: 3,
      partitions: {
        "2": partition.merge(id: 2),
        "0": partition
      }
    }
  end

  context "when topic is valid" do
    it { assert(contract.call(topic).success?) }
  end

  context "when partitions is empty" do
    before { topic[:partitions] = {} }

    it { assert(contract.call(topic).success?) }
  end

  %i[name partitions_cnt partitions].each do |key|
    context "when #{key} is missing" do
      before { topic.delete(key) }

      it { assert_equal({ key => "needs to be present" }, contract.call(topic).errors) }
    end
  end

  {
    name: :orders,
    partitions_cnt: "3",
    partitions: []
  }.each do |key, value|
    context "when #{key} is #{value.inspect}" do
      before { topic[key] = value }

      it { assert_equal([key], contract.call(topic).errors.keys) }
    end
  end

  context "when a partition is not a hash" do
    before { topic[:partitions][:"2"] = 2 }

    it { assert_equal([:partitions], contract.call(topic).errors.keys) }
  end

  context "when a partition key is missing" do
    before { topic[:partitions][:"2"].delete(:lag) }

    it "names the partition and the key" do
      assert_equal(
        { "partitions.2.lag": "needs to be present" },
        contract.call(topic).errors
      )
    end
  end

  context "when partitions of the topic are invalid" do
    before do
      topic[:partitions][:"2"].delete(:lag)
      topic[:partitions][:"0"][:poll_state] = 1
    end

    it "reports each of them" do
      assert_equal(
        %i[partitions.2.lag partitions.0.poll_state],
        contract.call(topic).errors.keys
      )
    end
  end

  context "when the topic and a partition are invalid" do
    before do
      topic.delete(:name)
      topic[:partitions][:"2"].delete(:lag)
    end

    it { assert_equal({ name: "needs to be present" }, contract.call(topic).errors) }
  end
end
