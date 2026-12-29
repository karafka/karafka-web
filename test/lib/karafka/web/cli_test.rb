# frozen_string_literal: true

describe_current do
  let(:cli_class) { described_class }

  describe "#commands" do
    let(:expected_commands) do
      [
        Karafka::Web::Cli::Help,
        Karafka::Web::Cli::Install,
        Karafka::Web::Cli::Migrate,
        Karafka::Web::Cli::Reset,
        Karafka::Web::Cli::Uninstall
      ]
    end

    it "expect to include all supported commands" do
      assert_equal(expected_commands, cli_class.send(:commands))
    end
  end

  describe ".start" do
    # Built the same way WaterDrop does, so its cause is the wrapped broker error
    let(:produce_error) do
      rdkafka_error = Rdkafka::RdkafkaError.new(Rdkafka::Bindings::RD_KAFKA_RESP_ERR__TIMED_OUT)

      begin
        begin
          raise rdkafka_error
        rescue Rdkafka::RdkafkaError
          raise WaterDrop::Errors::ProduceError, rdkafka_error.inspect
        end
      rescue WaterDrop::Errors::ProduceError => e
        e
      end
    end

    before do
      @original_argv = ARGV.dup
      ARGV.replace(["install"])
    end

    after { ARGV.replace(@original_argv) }

    it "expect to print the broker failure and exit with 1" do
      error = Rdkafka::RdkafkaError.new(Rdkafka::Bindings::RD_KAFKA_RESP_ERR__TIMED_OUT)
      Karafka::Web::Cli::Install.stubs(:new).raises(error)

      exit_error = nil
      assert_output(/Local: Timed out/) do
        exit_error = assert_raises(SystemExit) { cli_class.start }
      end

      assert_equal 1, exit_error.status
    end

    it "expect to print the produce failure and exit with 1" do
      Karafka::Web::Cli::Install.stubs(:new).raises(produce_error)

      exit_error = nil
      assert_output("Local: Timed out (timed_out)\n") do
        exit_error = assert_raises(SystemExit) { cli_class.start }
      end

      assert_equal 1, exit_error.status
    end

    it "expect to print the batch produce failure and exit with 1" do
      rdkafka_error = Rdkafka::RdkafkaError.new(Rdkafka::Bindings::RD_KAFKA_RESP_ERR__TIMED_OUT)
      produce_many_error = nil

      begin
        begin
          raise rdkafka_error
        rescue Rdkafka::RdkafkaError
          raise WaterDrop::Errors::ProduceManyError.new([], rdkafka_error.inspect)
        end
      rescue WaterDrop::Errors::ProduceManyError => e
        produce_many_error = e
      end

      Karafka::Web::Cli::Install.stubs(:new).raises(produce_many_error)

      exit_error = nil
      assert_output("Local: Timed out (timed_out)\n") do
        exit_error = assert_raises(SystemExit) { cli_class.start }
      end

      assert_equal 1, exit_error.status
    end

    it "expect not to catch produce errors not caused by a broker failure" do
      produce_error = WaterDrop::Errors::ProduceError.new("some other failure")
      Karafka::Web::Cli::Install.stubs(:new).raises(produce_error)

      raised = assert_raises(WaterDrop::Errors::ProduceError) { cli_class.start }

      assert_same produce_error, raised
    end

    it "expect not to catch other errors" do
      Karafka::Web::Cli::Install.stubs(:new).raises(StandardError, "boom")

      assert_raises(StandardError) { cli_class.start }
    end
  end
end
