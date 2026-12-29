# frozen_string_literal: true

module Karafka
  module Web
    # Web CLI
    class Cli < Karafka::Cli
      # Exit code used when a command fails because the cluster could not serve its operations
      ERROR_EXIT_CODE = 1

      private_constant :ERROR_EXIT_CODE

      class << self
        # Starts the CLI mapping broker failures to a printed message and a clean exit
        def start
          super
        rescue Rdkafka::RdkafkaError => e
          puts e.message

          exit(ERROR_EXIT_CODE)
        end

        private

        # @return [Array<Class>] command classes
        def commands
          Base.commands
        end
      end
    end
  end
end
