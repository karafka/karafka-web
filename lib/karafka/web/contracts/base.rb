# frozen_string_literal: true

module Karafka
  module Web
    # Namespace for contracts across the web
    module Contracts
      # Base for all the contracts
      class Base < ::Karafka::Core::Contractable::Contract
        # Root validation scope, mirroring the frozen empty default Contractable uses internally
        NO_SCOPE = [].freeze

        private_constant :NO_SCOPE

        class << self
          # This layer is not for users extensive feedback, thus we can easily use the minimum
          # error messaging there is.
          def configure
            return super if block_given?

            super do |config|
              config.error_messages = YAML.safe_load_file(
                File.join(Karafka::Web.gem_root, "config", "locales", "errors.yml")
              ).fetch("en").fetch("validations").fetch("web")
            end
          end
        end

        # @param data [Hash] data for validation
        # @return [Boolean] true if all good
        # @raise [Errors::ContractError] invalid report
        def validate!(data)
          super(data, Errors::ContractError)
        end

        # @param data [Hash] data for validation
        # @param scope [Array] nested validation scope used internally by Contractable
        # @return [Result] validation result
        # @note Form values arrive as UTF-8 strings and may hold invalid byte sequences.
        #   Pattern rules would raise `ArgumentError` on such strings, so we re-tag them
        #   as binary in a validation-only copy. The rules then reject them with a normal
        #   per-field error instead of the request failing with a 500. The bytes are never
        #   changed and the original data is never modified, so values that pass validation
        #   (for example a binary publish payload) are used and displayed unchanged.
        def call(data, scope: NO_SCOPE)
          super(invalid_utf8?(data) ? to_binary(data) : data, scope: scope)
        end

        private

        # @param value [Object] any value from the validated data
        # @return [Boolean] true if any string within the value has an invalid UTF-8
        #   byte sequence
        def invalid_utf8?(value)
          case value
          when Hash then value.each_value.any? { |val| invalid_utf8?(val) }
          when Array then value.any? { |val| invalid_utf8?(val) }
          when String then !value.valid_encoding?
          else false
          end
        end

        # @param value [Object] any value from the validated data
        # @return [Object] a copy of the value with every invalid UTF-8 string re-tagged
        #   as binary. The bytes themselves are never changed.
        def to_binary(value)
          case value
          when Hash then value.transform_values { |val| to_binary(val) }
          when Array then value.map { |val| to_binary(val) }
          when String then value.valid_encoding? ? value : value.b
          else value
          end
        end
      end
    end
  end
end
