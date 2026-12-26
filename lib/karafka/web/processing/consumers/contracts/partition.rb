# frozen_string_literal: true

module Karafka
  module Web
    module Processing
      module Consumers
        module Contracts
          # Ingest expectations for each partition of a topic
          class Partition < Web::Contracts::Base
            configure

            # Partition fields expected to hold integers. The validation rules and the cheap
            # `well_formed?` pre-check both come from these lists, so they cannot drift apart
            INTEGERS = %i[
              id lag lag_d lag_stored lag_stored_d committed_offset stored_offset hi_offset
              ls_offset ls_offset_fd poll_state_ch
            ].freeze

            # Partition fields expected to hold strings
            STRINGS = %i[fetch_state poll_state].freeze

            class << self
              # Tells whether partition details match the expected field types without running
              # the full validation and without building any error messages
              #
              # @param details [Hash] one value of a topic partitions hash
              # @return [Boolean] do all the expected fields exist with the expected types
              #
              # @note Assumes `details` is a Hash. Callers reach it through the Topic contract,
              #   which requires partitions to be a hash of hashes before this runs.
              def well_formed?(details)
                INTEGERS.each { |key| return false unless details[key].is_a?(Integer) }
                STRINGS.each { |key| return false unless details[key].is_a?(String) }

                true
              end
            end

            INTEGERS.each do |key|
              required(key) { |val| val.is_a?(Integer) }
            end

            STRINGS.each do |key|
              required(key) { |val| val.is_a?(String) }
            end
          end
        end
      end
    end
  end
end
