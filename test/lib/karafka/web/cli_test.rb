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

    it "expect not to catch other errors" do
      Karafka::Web::Cli::Install.stubs(:new).raises(StandardError, "boom")

      assert_raises(StandardError) { cli_class.start }
    end
  end
end
