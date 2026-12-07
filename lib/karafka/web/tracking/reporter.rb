# frozen_string_literal: true

module Karafka
  module Web
    module Tracking
      # Base reporter from which all the reports should inherit
      class Reporter
        include ::Karafka::Core::Helpers::Time

        # Can this reporter report. Since some reporters may report only in part of the processes
        # where Karafka is used (like `karafka server`) each may implement more complex rules.
        #
        # The basic is not to report unless we have a producer and this producer is active
        #
        # @return [Boolean]
        def active?
          return false unless ::Karafka::Web.producer
          return false unless ::Karafka::Web.producer.status.active?
          return false unless ::Karafka::Web.config.tracking.active

          true
        end

        private

        # @param data [Hash] report or error to dispatch
        # @return [String] data as JSON
        # @note Tags are converted first, because `Karafka::Core::Taggable::Tags#to_json` calls
        #   `Array#to_json`, which ActiveSupport overrides and which fails with json 3
        def generate_json(data)
          ::JSON.generate(untag(data))
        end

        # @param value [Object] report value
        # @return [Object] value with tags replaced by arrays of their values
        def untag(value)
          case value
          when Hash then value.transform_values { |nested| untag(nested) }
          when Array then value.map { |nested| untag(nested) }
          when ::Karafka::Core::Taggable::Tags then value.to_a
          else value
          end
        end
      end
    end
  end
end
