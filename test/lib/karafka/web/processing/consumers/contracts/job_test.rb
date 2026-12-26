# frozen_string_literal: true

describe_current do
  let(:contract) { described_class.new }

  let(:job) do
    {
      consumer: "OrdersConsumer",
      consumer_group: "example_app",
      topic: "orders",
      partition: 2,
      first_offset: 327_359,
      last_offset: 327_361,
      committed_offset: 327_358,
      messages: 3,
      updated_at: 1_690_883_271.534,
      status: "running",
      type: "consume",
      tags: %w[active_job VisitorsJob]
    }
  end

  context "when job is valid" do
    it { assert(contract.call(job).success?) }
  end

  context "when it is a pending job" do
    before { job[:status] = "pending" }

    it { assert(contract.call(job).success?) }
  end

  context "when it has extra keys the views do not read" do
    before { job.merge!(processing_lag: 0, consumption_lag: 250) }

    it { assert(contract.call(job).success?) }
  end

  context "when updated_at is an integer" do
    before { job[:updated_at] = 1_690_883_271 }

    it { assert(contract.call(job).success?) }
  end

  context "when status is not a Karafka job status" do
    before { job[:status] = "processing" }

    it { assert(contract.call(job).success?) }
  end

  %i[
    consumer consumer_group topic partition first_offset last_offset
    committed_offset messages updated_at status type tags
  ].each do |key|
    context "when #{key} is missing" do
      before { job.delete(key) }

      it { assert_equal({ key => "must be present" }, contract.call(job).errors) }
    end
  end

  [
    [:consumer, :OrdersConsumer],
    [:consumer_group, nil],
    [:topic, 1],
    [:partition, "2"],
    [:first_offset, 1.5],
    [:last_offset, nil],
    [:last_offset, "x"],
    [:committed_offset, nil],
    [:committed_offset, "327358"],
    [:messages, nil],
    [:messages, 3.5],
    [:updated_at, "1690883271"],
    [:status, :running],
    [:type, nil],
    [:type, :consume],
    [:tags, nil],
    [:tags, "x"]
  ].each do |key, value|
    context "when #{key} is #{value.inspect}" do
      before { job[key] = value }

      it { assert_equal([key], contract.call(job).errors.keys) }
    end
  end

  context "when tags holds a non string" do
    before { job[:tags] = [nil] }

    it { assert_equal([:tags], contract.call(job).errors.keys) }
  end
end
