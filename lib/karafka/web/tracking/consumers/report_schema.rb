# frozen_string_literal: true

module Karafka
  module Web
    module Tracking
      module Consumers
        # Single owner of the consumers report schema compatibility rule: how a report schema
        # version relates to the one used by this process and whether a given report is usable
        module ReportSchema
          # Current reports version for comparing
          CURRENT_VERSION = ::Gem::Version.new(
            ::Karafka::Web::Schemas::CONSUMERS_REPORTS_VERSION
          )

          private_constant :CURRENT_VERSION

          class << self
            # @param version [String, nil] schema version of a consumers report
            # @return [Symbol] is the given version older, newer or current against this process
            # @raise [ArgumentError] raised when the version is not a well formed version string
            def classify(version)
              message_version = ::Gem::Version.new(version)

              return :older if message_version < CURRENT_VERSION
              return :newer if message_version > CURRENT_VERSION

              :current
            end

            # @param version [String, nil] schema version of a consumers report
            # @return [Boolean] does the version match exactly the one used by this process
            #
            # @note Exact match on purpose. Some users have gradual deployments where they slowly
            #   rollout new versions of consumers and for this time we want to indicate which
            #   instances have an incompatible schema. We do not differentiate between reporting
            #   older or newer. Any incompatibility reports as incompatible. That's for the sake
            #   of simplicity as the long term goal for the user is anyhow to align those.
            #
            # @note Compares strings and not versions on purpose: a malformed version gives false
            #   instead of raising, so readers of raw reports data never crash on it.
            def current?(version)
              version == ::Karafka::Web::Schemas::CONSUMERS_REPORTS_VERSION
            end

            # @param version [String, nil] schema version of a consumers report
            # @return [Boolean] can the version be compared at all
            #
            # @note A missing version is readable: it marks a legacy report. Ingest rejects
            #   unreadable versions before the schema comparison and `renderable?` refuses
            #   them, so the rule lives in one place and the UI never shows a report that
            #   ingest would not accept.
            def readable?(version)
              return true if version.nil?
              return false unless version.is_a?(String)

              ::Gem::Version.correct?(version)
            end

            # Tells whether a deserialized consumers report is usable. The reports topic also
            # holds reports that the processing rejected, so only reports passing the same ingest
            # contracts are usable
            #
            # @param report [Object] deserialized report
            # @return [Boolean] can we use this report
            def renderable?(report)
              return false unless report.is_a?(Hash)
              return false unless readable?(report[:schema_version])

              contract = if current?(report[:schema_version])
                Processing::Consumers::Contracts::Report
              else
                Processing::Consumers::Contracts::LegacyReport
              end

              contract.new.call(report).success?
            end
          end
        end
      end
    end
  end
end
