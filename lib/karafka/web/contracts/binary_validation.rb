# frozen_string_literal: true

module Karafka
  module Web
    module Contracts
      # Opt-in for contracts that match submitted or configured strings against a pattern.
      # It re-tags any string holding an invalid UTF-8 byte sequence as binary in a
      # validation-only copy, so a pattern rule rejects it with a normal per-field error.
      # The bytes are never changed and the source data is never modified, so values that
      # pass validation are used and displayed unchanged.
      module BinaryValidation
        # Runs validation on a copy of the data with invalid UTF-8 strings re-tagged as binary.
        #
        # @param data [Hash] data for validation
        # @return [Result] validation result
        # @note Forwards the remaining arguments (the validation scope) to the contract.
        def call(data, ...)
          super(invalid_utf8?(data) ? to_binary(data) : data, ...)
        end

        private

        # @param value [Object] any value from the validated data
        # @return [Boolean] true if any string within the value has an invalid UTF-8 byte sequence
        def invalid_utf8?(value)
          case value
          when Hash then value.any? { |_key, val| invalid_utf8?(val) }
          when String then !value.valid_encoding?
          else false
          end
        end

        # @param value [Object] any value from the validated data
        # @return [Object] a copy of the value with every invalid UTF-8 string re-tagged as
        #   binary. The bytes themselves are never changed.
        def to_binary(value)
          case value
          when Hash then value.transform_values { |val| to_binary(val) }
          when String then value.valid_encoding? ? value : value.b
          else value
          end
        end
      end
    end
  end
end
