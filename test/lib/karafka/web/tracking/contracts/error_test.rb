# frozen_string_literal: true

describe_current do
  let(:contract) { described_class.new }

  let(:error) do
    {
      schema_version: "1.2.0",
      id: SecureRandom.uuid,
      type: "librdkafka.dispatch_error",
      error_class: "StandardError",
      error_message: "Raised",
      backtrace: "lib/file.rb",
      details: {},
      occurred_at: Time.now.to_f,
      process: {
        id: "my-process",
        tags: %w[a b]
      }
    }
  end

  it { assert(contract.call(error).success?) }

  context "when validating id" do
    context "when missing" do
      before { error.delete(:id) }

      it { refute(contract.call(error).success?) }
    end

    context "when not a string" do
      before { error[:id] = 123 }

      it { refute(contract.call(error).success?) }
    end

    context "when empty" do
      before { error[:id] = "" }

      it { refute(contract.call(error).success?) }
    end

    context "when valid uuid" do
      before { error[:id] = SecureRandom.uuid }

      it { assert(contract.call(error).success?) }
    end
  end

  context "when validating schema_version" do
    context "when missing" do
      before { error.delete(:schema_version) }

      it { refute(contract.call(error).success?) }
    end

    context "when not a string" do
      before { error[:schema_version] = 1 }

      it { refute(contract.call(error).success?) }
    end
  end

  context "when validating type" do
    context "when missing" do
      before { error.delete(:type) }

      it { refute(contract.call(error).success?) }
    end

    context "when not a string" do
      before { error[:type] = 1 }

      it { refute(contract.call(error).success?) }
    end

    context "when empty" do
      before { error[:type] = "" }

      it { refute(contract.call(error).success?) }
    end
  end

  context "when validating error_class" do
    context "when missing" do
      before { error.delete(:error_class) }

      it { refute(contract.call(error).success?) }
    end

    context "when not a string" do
      before { error[:error_class] = 1 }

      it { refute(contract.call(error).success?) }
    end

    context "when empty" do
      before { error[:error_class] = "" }

      it { refute(contract.call(error).success?) }
    end
  end

  context "when validating error_message" do
    context "when missing" do
      before { error.delete(:error_message) }

      it { refute(contract.call(error).success?) }
    end

    context "when not a string" do
      before { error[:error_message] = 1 }

      it { refute(contract.call(error).success?) }
    end

    context "when empty" do
      before { error[:error_message] = "" }

      it { assert(contract.call(error).success?) }
    end
  end

  context "when validating backtrace" do
    context "when missing" do
      before { error.delete(:backtrace) }

      it { refute(contract.call(error).success?) }
    end

    context "when not a string" do
      before { error[:backtrace] = 1 }

      it { refute(contract.call(error).success?) }
    end

    context "when empty" do
      before { error[:backtrace] = "" }

      it { assert(contract.call(error).success?) }
    end
  end

  context "when validating details" do
    context "when missing" do
      before { error.delete(:details) }

      it { refute(contract.call(error).success?) }
    end

    context "when not a string" do
      before { error[:details] = 1 }

      it { refute(contract.call(error).success?) }
    end

    context "when empty" do
      before { error[:details] = {} }

      it { assert(contract.call(error).success?) }
    end

    context "when not empty" do
      before { error[:details] = { rand => rand } }

      it { assert(contract.call(error).success?) }
    end
  end

  context "when validating occurred_at" do
    context "when missing" do
      before { error.delete(:occurred_at) }

      it { refute(contract.call(error).success?) }
    end

    context "when a string" do
      before { error[:occurred_at] = "1" }

      it { refute(contract.call(error).success?) }
    end

    context "when empty" do
      before { error[:occurred_at] = nil }

      it { refute(contract.call(error).success?) }
    end

    context "when numeric" do
      before { error[:occurred_at] = 1_685_459_118.65 }

      it { assert(contract.call(error).success?) }
    end
  end

  context "when validating process id" do
    context "when missing" do
      before { error[:process].delete(:id) }

      it { refute(contract.call(error).success?) }
    end

    context "when not a string" do
      before { error[:process][:id] = 1 }

      it { refute(contract.call(error).success?) }
    end

    context "when empty" do
      before { error[:process][:id] = "" }

      it { refute(contract.call(error).success?) }
    end
  end

  context "when validating process tags" do
    context "when missing" do
      before { error[:process].delete(:tags) }

      it { assert(contract.call(error).success?) }
    end

    context "when not an array" do
      before { error[:process][:tags] = 1 }

      it { refute(contract.call(error).success?) }
    end

    context "when an array with a non-string element" do
      before { error[:process][:tags] = ["a", 1] }

      it { refute(contract.call(error).success?) }
    end

    context "when a Tags object" do
      before { error[:process][:tags] = Karafka::Core::Taggable::Tags.new }

      it { refute(contract.call(error).success?) }
    end

    context "when an empty array" do
      before { error[:process][:tags] = [] }

      it { assert(contract.call(error).success?) }
    end
  end
end
