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
        visits: { name: "visits", partitions_cnt: 1, partitions: { "0": partition } }
      }
    }
  end

  let(:consumer_group) do
    {
      id: "example_app",
      subscription_groups: {
        c4ca4238a0b9_0: subscription_group,
        c81e728d9d4c_1: subscription_group.merge(id: "c81e728d9d4c_1")
      }
    }
  end

  context "when consumer group is valid" do
    it { assert(contract.call(consumer_group).success?) }
  end

  context "when subscription_groups is empty" do
    before { consumer_group[:subscription_groups] = {} }

    it { assert(contract.call(consumer_group).success?) }
  end

  %i[id subscription_groups].each do |key|
    context "when #{key} is missing" do
      before { consumer_group.delete(key) }

      it { assert_equal({ key => "needs to be present" }, contract.call(consumer_group).errors) }
    end
  end

  {
    id: :example_app,
    subscription_groups: []
  }.each do |key, value|
    context "when #{key} is #{value.inspect}" do
      before { consumer_group[key] = value }

      it { assert_equal([key], contract.call(consumer_group).errors.keys) }
    end
  end

  context "when a subscription group is not a hash" do
    before { consumer_group[:subscription_groups][:c81e728d9d4c_1] = nil }

    it { assert_equal([:subscription_groups], contract.call(consumer_group).errors.keys) }
  end

  context "when a subscription group is empty" do
    before { consumer_group[:subscription_groups][:c81e728d9d4c_1] = {} }

    it "reports its keys instead of raising" do
      assert_equal(
        %i[
          subscription_groups.c81e728d9d4c_1.id
          subscription_groups.c81e728d9d4c_1.instance_id
          subscription_groups.c81e728d9d4c_1.topics
          subscription_groups.c81e728d9d4c_1.state.join_state
          subscription_groups.c81e728d9d4c_1.state.rebalance_reason
          subscription_groups.c81e728d9d4c_1.state.stateage
          subscription_groups.c81e728d9d4c_1.state.rebalance_age
          subscription_groups.c81e728d9d4c_1.state.rebalance_cnt
          subscription_groups.c81e728d9d4c_1.state.poll_age
        ].sort,
        contract.call(consumer_group).errors.keys.sort
      )
    end
  end

  context "when a subscription group key is missing" do
    before { consumer_group[:subscription_groups][:c81e728d9d4c_1].delete(:instance_id) }

    it "names the subscription group and the key" do
      assert_equal(
        { "subscription_groups.c81e728d9d4c_1.instance_id": "needs to be present" },
        contract.call(consumer_group).errors
      )
    end
  end

  context "when a partition deep in the tree is invalid" do
    before do
      consumer_group[:subscription_groups][:c81e728d9d4c_1] = subscription_group.merge(
        id: "c81e728d9d4c_1",
        topics: {
          visits: {
            name: "visits",
            partitions_cnt: 1,
            partitions: { "0": partition.merge(lag: "2") }
          }
        }
      )
    end

    it "names the full path" do
      assert_equal(
        %i[subscription_groups.c81e728d9d4c_1.topics.visits.partitions.0.lag],
        contract.call(consumer_group).errors.keys
      )
    end
  end

  context "when the id and a subscription group are invalid" do
    before do
      consumer_group[:id] = nil
      consumer_group[:subscription_groups][:c81e728d9d4c_1].delete(:id)
    end

    it { assert_equal([:id], contract.call(consumer_group).errors.keys) }
  end
end
