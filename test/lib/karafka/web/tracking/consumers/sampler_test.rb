# frozen_string_literal: true

describe_current do
  let(:sampler) { described_class.new }

  context "when we do not run system sampling and start with empty state" do
    let(:process) { sampler.to_report[:process] }
    let(:stats) { sampler.to_report[:stats] }
    let(:versions) { sampler.to_report[:versions] }

    it { assert_includes(sampler.to_report.keys, :schema_version) }
    it do
      assert_equal(
        Karafka::Web::Schemas::CONSUMERS_REPORTS_VERSION,
        sampler.to_report[:schema_version]
      )
    end
    it { assert_equal("consumer", sampler.to_report[:type]) }
    it { refute_nil(sampler.to_report[:dispatched_at]) }
    it { assert_empty(sampler.to_report[:jobs]) }
    it { assert_empty(sampler.to_report[:consumer_groups]) }
    it { refute_nil(process[:started_at]) }
    it { assert_includes(process[:id], Socket.gethostname) }
    it { assert_equal("initialized", process[:status]) }
    it { assert_equal({ active: 0, standby: 0 }, process[:listeners]) }
    it { assert_equal(0, process[:workers]) }
    it { assert_equal(0, process[:memory_usage]) }
    it { assert_equal(0, process[:memory_total_usage]) }
    it { refute_nil(process[:memory_size]) }
    it { assert(process[:cpus] > 0) }
    it { assert_equal(0, process[:threads]) }
    it { assert_equal([-1, -1, -1], process[:cpu_usage]) }
    it { assert_equal(Karafka::Process.tags.to_a, process[:tags]) }
    it { assert_kind_of(Array, process[:tags]) }
    it { assert_includes(versions[:ruby], "ruby") }
    it { assert_equal(Karafka::VERSION, versions[:karafka]) }
    it { assert_equal(Karafka::Core::VERSION, versions[:karafka_core]) }
    it { assert_equal(WaterDrop::VERSION, versions[:waterdrop]) }
    it { assert_equal(Rdkafka::VERSION, versions[:rdkafka]) }
    it { assert_equal(Rdkafka::LIBRDKAFKA_VERSION, versions[:librdkafka]) }
    it { assert_equal(0, stats[:busy]) }
    it { assert_equal(0, stats[:enqueued]) }
    it { assert_equal(0, stats[:utilization]) }
    it { assert_equal(0, stats[:total][:batches]) }
    it { assert_equal(0, stats[:total][:dead]) }
    it { assert_equal(0, stats[:total][:errors]) }
    it { assert_equal(0, stats[:total][:messages]) }
    it { assert_equal(0, stats[:total][:retries]) }
  end

  describe "#clear" do
    before do
      sampler.track do |sampler|
        sampler.counters[:messages] += 1
        sampler.jobs[:test] = 1
        sampler.consumer_groups[:test] = 1
        sampler.errors << 1
        sampler.pauses[:test] = 1
      end

      sampler.clear
    end

    it "expect to clear counters" do
      assert_equal(0, sampler.counters[:messages])
    end

    it "expect not to clear jobs" do
      refute_empty(sampler.jobs)
    end

    it "expect not to clear pauses" do
      refute_empty(sampler.pauses)
    end

    it "expect not to clear consumer_groups" do
      refute_empty(sampler.consumer_groups)
    end

    it "expect to clear errors" do
      assert_empty(sampler.errors)
    end
  end

  describe "#sample" do
    let(:process) { sampler.to_report[:process] }

    before { sampler.sample }

    it { refute_equal(0, process[:memory_usage]) }
    it { refute_equal(0, process[:memory_total_usage]) }
    it { refute_equal(0, process[:threads]) }
    it { refute_equal([-1, -1, -1], process[:cpu_usage]) }
  end

  describe "#to_report tags" do
    let(:tags) { ::Karafka::Core::Taggable::Tags.new }
    let(:other_tags) { ::Karafka::Core::Taggable::Tags.new }

    before do
      tags.add(:worker, "worker1")
      other_tags.add(:worker, "worker2")
      sampler.jobs[:one] = { type: "consume", tags: tags }
      sampler.jobs[:two] = { type: "consume", tags: other_tags }
    end

    it "expect to report process tags as an array" do
      assert_kind_of(Array, sampler.to_report[:process][:tags])
    end

    it "expect job tags added after capture to reach the report" do
      tags.add(:late, "late")

      assert_equal(["worker1", "late"], sampler.to_report[:jobs][0][:tags])
    end

    it "expect each job to get its own tags array" do
      report_jobs = sampler.to_report[:jobs]

      assert_kind_of(Array, report_jobs[0][:tags])
      assert_equal(["worker1"], report_jobs[0][:tags])
      assert_equal(["worker2"], report_jobs[1][:tags])
    end

    it "expect the stored job hashes to keep the live Tags objects" do
      sampler.to_report

      assert_same(tags, sampler.jobs[:one][:tags])
      assert_same(other_tags, sampler.jobs[:two][:tags])
    end

    it "expect the generated report JSON to equal what Tags produced" do
      report = sampler.to_report
      legacy = report.merge(
        process: report[:process].merge(tags: Karafka::Process.tags),
        jobs: [{ type: "consume", tags: tags }, { type: "consume", tags: other_tags }]
      )

      assert_equal(
        Karafka::Web::Json.generate(report),
        Karafka::Web::Json.generate(legacy)
      )
    end
  end

  describe "system metrics collector selection" do
    context "when running outside container (real behavior)" do
      it "instantiates Os metrics collector as cgroups are not available" do
        sampler = described_class.new
        # Test through public API - memory_size should work (from Os class)
        assert(sampler.to_report[:process][:memory_size] > 0)
      end
    end

    context "when cgroups are available (simulated)" do
      it "uses the Container metrics collector memory limit" do
        Karafka::Web::Tracking::Consumers::Sampler::Metrics::Container.stubs(:active?).returns(true)
        Karafka::Web::Tracking::Consumers::Sampler::Metrics::Container.stubs(:memory_limit).returns(123)
        sampler = described_class.new

        assert_equal(123, sampler.to_report[:process][:memory_size])
      end
    end

    context "when cgroups are not available (simulated)" do
      it "uses the Os metrics collector memory size" do
        Karafka::Web::Tracking::Consumers::Sampler::Metrics::Container.stubs(:active?).returns(false)
        Karafka::Web::Tracking::Consumers::Sampler::Metrics::Container.stubs(:memory_limit).returns(123)
        sampler = described_class.new

        refute_equal(123, sampler.to_report[:process][:memory_size])
      end
    end
  end
end
