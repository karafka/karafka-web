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

  let(:subscription_group) do
    {
      id: "c4ca4238a0b9_0",
      instance_id: false,
      state: {
        join_state: "steady",
        rebalance_reason: "Metadata for subscribed topic(s) has changed",
        stateage: 90_002,
        rebalance_age: 90_000,
        rebalance_cnt: 1,
        poll_age: 12
      },
      topics: {
        visits: { name: "visits", partitions_cnt: 1, partitions: { "0": partition } },
        orders: { name: "orders", partitions_cnt: 2, partitions: { "1": partition.merge(id: 1) } }
      }
    }
  end

  context "when subscription group is valid" do
    it { assert(contract.call(subscription_group).success?) }
  end

  context "when instance_id is a string" do
    before { subscription_group[:instance_id] = "instance-1" }

    it { assert(contract.call(subscription_group).success?) }
  end

  context "when poll_age is a float" do
    before { subscription_group[:state][:poll_age] = 12.5 }

    it { assert(contract.call(subscription_group).success?) }
  end

  context "when it has no member_id or state values that only Ruby reports" do
    it { refute(subscription_group.key?(:member_id)) }
    it { refute(subscription_group[:state].key?(:state)) }
    it { assert(contract.call(subscription_group).success?) }
  end

  %i[id instance_id topics].each do |key|
    context "when #{key} is missing" do
      before { subscription_group.delete(key) }

      it { assert_equal({ key => "needs to be present" }, contract.call(subscription_group).errors) }
    end
  end

  context "when state is missing" do
    before { subscription_group.delete(:state) }

    it "reports each state key" do
      assert_equal(
        %i[
          state.join_state state.rebalance_reason state.stateage
          state.rebalance_age state.rebalance_cnt state.poll_age
        ],
        contract.call(subscription_group).errors.keys
      )
    end
  end

  {
    id: :c4ca4238a0b9_0,
    instance_id: true,
    topics: []
  }.each do |key, value|
    context "when #{key} is #{value.inspect}" do
      before { subscription_group[key] = value }

      it { assert_equal([key], contract.call(subscription_group).errors.keys) }
    end
  end

  context "when a topic is not a hash" do
    before { subscription_group[:topics][:orders] = "orders" }

    it { assert_equal([:topics], contract.call(subscription_group).errors.keys) }
  end

  %i[join_state rebalance_reason stateage rebalance_age rebalance_cnt poll_age].each do |key|
    context "when state #{key} is missing" do
      before { subscription_group[:state].delete(key) }

      it do
        assert_equal(
          { "state.#{key}": "needs to be present" },
          contract.call(subscription_group).errors
        )
      end
    end
  end

  {
    join_state: :steady,
    rebalance_reason: nil,
    stateage: 1.5,
    rebalance_age: "90000",
    rebalance_cnt: 1.0,
    poll_age: "12"
  }.each do |key, value|
    context "when state #{key} is #{value.inspect}" do
      before { subscription_group[:state][key] = value }

      it { assert_equal([:"state.#{key}"], contract.call(subscription_group).errors.keys) }
    end
  end

  context "when a topic key is missing" do
    before { subscription_group[:topics][:orders].delete(:partitions_cnt) }

    it "names the topic and the key" do
      assert_equal(
        { "topics.orders.partitions_cnt": "needs to be present" },
        contract.call(subscription_group).errors
      )
    end
  end

  context "when a partition key is missing" do
    before { subscription_group[:topics][:orders][:partitions][:"1"].delete(:fetch_state) }

    it "names the topic, the partition and the key" do
      assert_equal(
        { "topics.orders.partitions.1.fetch_state": "needs to be present" },
        contract.call(subscription_group).errors
      )
    end
  end

  context "when the state and a topic are invalid" do
    before do
      subscription_group[:state].delete(:poll_age)
      subscription_group[:topics][:orders].delete(:name)
    end

    it do
      assert_equal(
        { "state.poll_age": "needs to be present" },
        contract.call(subscription_group).errors
      )
    end
  end
end
