# frozen_string_literal: true

require "erb"
require "ripper"

describe_current do
  let(:reporter) { described_class.new }

  describe "#active?" do
    context "when producer is not yet created" do
      before { Karafka.stubs(:producer).returns(nil) }

      it { refute(reporter.active?) }
    end

    context "when producer is not active" do
      before { Karafka.producer.status.stubs(:active?).returns(false) }

      it { refute(reporter.active?) }
    end

    context "when producer exists but karafka is not even initializing" do
      before { Karafka::App.stubs(:initializing?).returns(true) }

      it { refute(reporter.active?) }
    end

    context "when producer exists but karafka is not initialized" do
      before do
        Karafka::App.stubs(:initializing?).returns(false)
        Karafka::App.stubs(:initialized?).returns(true)
      end

      it { refute(reporter.active?) }
    end

    context "when producer exists and is active and server is running" do
      before do
        Karafka::App.stubs(:initializing?).returns(false)
        Karafka::App.stubs(:initialized?).returns(false)
      end

      it { assert(reporter.active?) }
    end
  end

  describe "#produce" do
    let(:producer) { Karafka::Web.producer }
    let(:messages) { Array.new(sync_threshold) { { topic: "topic", payload: "payload" } } }
    let(:sync_threshold) { Karafka::Web.config.tracking.consumers.sync_threshold }

    context "when the sync dispatch fails" do
      it "expect to log the failure instead of raising" do
        producer.stubs(:produce_many_sync).raises(WaterDrop::Errors::ProduceManyError.new([], "msg_timed_out"))
        Karafka.logger.expects(:error).with(regexp_matches(/Failed to report consumers state: .*ProduceManyError - msg_timed_out/))

        assert_output("") { reporter.send(:produce, messages) }
      end
    end

    context "when the async dispatch fails" do
      it "expect to log the failure instead of raising" do
        producer.stubs(:produce_many_async).raises(WaterDrop::Errors::ProduceManyError.new([], "boom"))
        Karafka.logger.expects(:error).with(regexp_matches(/Failed to report consumers state: .*ProduceManyError - boom/))

        assert_output("") { reporter.send(:produce, messages.first(1)) }
      end
    end

    context "when the dispatch fails with an error not originating from the produce" do
      it "expect not to silence it" do
        producer.stubs(:produce_many_sync).raises(StandardError.new("other"))
        Karafka.logger.expects(:error).never

        assert_raises(StandardError) { reporter.send(:produce, messages) }
      end
    end

    context "when the producer is already closed" do
      it "expect to ignore it silently" do
        producer.stubs(:produce_many_sync).raises(WaterDrop::Errors::ProducerClosedError.new("closed"))
        Karafka.logger.expects(:error).never

        assert_output("") { reporter.send(:produce, messages) }
      end
    end
  end

  describe "#report!" do
    let(:producer) { Karafka::Web.producer }
    let(:report) { Fixtures.json("consumers_reports/current") }
    let(:error) { Fixtures.json("errors/current") }
    let(:tags) { Karafka::Core::Taggable::Tags.new }
    let(:untagged_error) { error.merge(details: error[:details].except(:tags)) }
    let(:errors) { [error_with(tags), untagged_error] }
    let(:sampler) { stub(sample: nil, clear: nil, to_report: report_with(tags), errors: errors) }
    let(:dispatched) { [] }

    def report_with(tags)
      report.merge(
        process: report[:process].merge(tags: tags),
        jobs: report[:jobs].map { |job| job.merge(tags: tags) }
      )
    end

    def error_with(tags)
      error.merge(
        process: error[:process].merge(tags: tags),
        details: error[:details].merge(tags: tags)
      )
    end

    before do
      tags.add(:role, "worker")
      tags.add(:attempt, "attempt: 2")
      Karafka::App.stubs(:initializing?).returns(false)
      Karafka::App.stubs(:initialized?).returns(false)
      Karafka::Web.config.tracking.consumers.stubs(:sampler).returns(sampler)
      Karafka::Web::Contracts::Base.any_instance.stubs(:validate!)
      producer.stubs(:produce_many_async).with { |messages| dispatched.concat(messages).any? }
    end

    context "when Hash#to_json and Array#to_json fail as with ActiveSupport and json 3" do
      before do
        Hash.any_instance.stubs(:to_json).raises(ArgumentError, "unknown keyword: quirks_mode")
        Array.any_instance.stubs(:to_json).raises(ArgumentError, "unknown keyword: quirks_mode")
      end

      it "expect to dispatch the report and the error with tags as arrays" do
        reporter.report!

        payloads = dispatched.map { |message| Zlib::Inflate.inflate(message[:payload]) }

        assert_equal(3, payloads.size)
        assert_equal(report_with(%w[worker attempt:\ 2]), JSON.parse(payloads[0], symbolize_names: true))
        assert_equal(error_with(%w[worker attempt:\ 2]), JSON.parse(payloads[1], symbolize_names: true))
        assert_equal(untagged_error, JSON.parse(payloads[2], symbolize_names: true))
      end
    end
  end

  describe "JSON generation in lib" do
    let(:lib_files) { Dir[Karafka::Web.gem_root.join("lib", "**", "*.{rb,erb}")] }

    it "expect not to use #to_json, which ActiveSupport overrides" do
      offenders = lib_files.select do |file|
        File.readlines(file).any? { |line| !line.match?(/\A\s*(#|<%#)/) && line.match?(/\bto_json\b/) }
      end

      assert_operator(lib_files.size, :>, 100)
      assert_empty(offenders)
    end

    it "expect not to reference ::JSON outside of Karafka::Web::Json" do
      json_proxy = Karafka::Web.gem_root.join("lib", "karafka", "web", "json.rb").to_s

      offenders = (lib_files - [json_proxy]).select do |file|
        source = File.read(file)
        source = ERB.new(source).src if file.end_with?(".erb")

        Ripper.lex(source).any? { |(_, type, token)| type == :on_const && token == "JSON" }
      end

      assert_includes(lib_files, json_proxy)
      assert_empty(offenders)
    end
  end
end
