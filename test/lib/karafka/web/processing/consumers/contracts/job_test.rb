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
      updated_at: 1_690_883_271.534,
      status: "running"
    }
  end

  context "when job is valid" do
    it { assert(contract.call(job).success?) }
  end

  context "when it has the Ruby tracking extra keys" do
    before { job.merge!(type: "consume", tags: %w[active_job], messages: 3) }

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

  %i[consumer consumer_group topic partition first_offset updated_at status].each do |key|
    context "when #{key} is missing" do
      before { job.delete(key) }

      it { assert_equal({ key => "needs to be present" }, contract.call(job).errors) }
    end
  end

  {
    consumer: :OrdersConsumer,
    consumer_group: nil,
    topic: 1,
    partition: "2",
    first_offset: 1.5,
    updated_at: "1690883271",
    status: :running
  }.each do |key, value|
    context "when #{key} is #{value.inspect}" do
      before { job[key] = value }

      it { assert_equal([key], contract.call(job).errors.keys) }
    end
  end
end
