# frozen_string_literal: true

module Karafka
  module Web
    # JSON proxy used by the whole Web UI, so no code references `::JSON` directly
    #
    # @note We never use `#to_json`. ActiveSupport overrides it, and on some Rails versions it
    #   fails with json 3
    module Json
      # Raised when the source is not valid JSON
      ParserError = ::JSON::ParserError

      class << self
        # @param object [Object] object to serialize
        # @return [String] JSON
        def generate(object)
          ::JSON.generate(object)
        end

        # @param object [Object] object to serialize
        # @return [String] human readable JSON
        def pretty_generate(object)
          ::JSON.pretty_generate(object)
        end

        # @param source [String] JSON to parse
        # @param options [Hash] `::JSON.parse` options
        # @option options [Boolean] :symbolize_names should keys be symbols
        # @option options [Boolean] :allow_duplicate_key should duplicated keys be accepted
        # @return [Object] parsed data
        def parse(source, **options)
          ::JSON.parse(source, **options)
        end
      end
    end
  end
end
