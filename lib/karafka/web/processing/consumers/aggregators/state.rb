# frozen_string_literal: true

module Karafka
  module Web
    module Processing
      # Namespace for consumer sub-components
      module Consumers
        module Aggregators
          # Aggregator that tracks consumers processes states, aggregates the metrics and converts
          # data points into a materialized current state.
          #
          # There are two types of metrics:
          #   - totals - metrics that represent absolute values like number of messages processed
          #     in total. Things that need to be incremented/updated with each incoming consumer
          #     process report. They cannot be "batch computed" because they do not represent a
          #     a state of time but progress.
          #   - aggregated state - a state that represents a "snapshot" of things happening right
          #     now. Right now is the moment of time on which we operate.
          class State < Base
            # Ordered, unconditional pipeline of steps that enrich the shared `Context` on each
            # incoming report. Order here IS the contract: `RegisterProcess` runs before
            # `EvictExpiredProcesses` because we want to evict using expired (stopped) data as it
            # was valid previously (this can happen when the web consumer had a lag and is
            # catching up), and `RefreshCurrentStats` runs last because it recomputes the
            # snapshot from whatever is left in `active_reports` after eviction.
            STEPS = [
              Steps::IncrementCounters,
              Steps::RegisterProcess,
              Steps::EvictExpiredProcesses,
              Steps::RefreshCurrentStats
            ].freeze

            # How many recent rejected reports we keep in the state
            MAX_REJECTIONS = 10

            # How many errors of one rejected report we keep. A report from a non-Ruby sender can
            # miss keys on every partition, so its errors grow with the number of partitions.
            MAX_REJECTION_ERRORS = 10

            private_constant :MAX_REJECTIONS, :MAX_REJECTION_ERRORS

            # @param schema_manager [Karafka::Web::Processing::Consumers::SchemaManager] schema
            #   manager that tracks the compatibility of schemas.
            def initialize(schema_manager)
              super()
              @schema_manager = schema_manager
            end

            # Uses provided process state report to update the current materialized state
            # @param report [Hash] consumer process state report
            # @param offset [Integer] offset of the message with the state report. This offset is
            #   needed as we need to be able to get all the consumers reports from a given offset.
            def add(report, offset)
              super(report)
              run_pipeline(report, offset)
            end

            # Registers or updates the given process state based on the report
            #
            # @param report [Hash]
            # @param offset [Integer]
            def add_state(report, offset)
              Steps::RegisterProcess.new(context(report, offset)).call
            end

            # Records a report that did not pass the ingest validation, so the Web UI can flag it
            #
            # @param report [Hash] rejected report
            # @param offset [Integer] offset of the message with the rejected report
            # @param errors [Hash] contract errors
            def add_rejection(report, offset, errors)
              process = report[:process]
              process_id = process[:id] if process.is_a?(Hash) && process[:id].is_a?(String)
              dispatched_at = report[:dispatched_at]
              dispatched_at = nil unless dispatched_at.is_a?(Numeric)

              # A clean restart replays the reports of the last window whose offset commit did
              # not reach Kafka, so the same rejection can arrive again. Storing it twice would
              # push other rejections out of the kept slots and renew their time. A stored
              # rejection at this or a higher offset with a not older report time covers it:
              # in a normal topic a new rejection always has a higher offset, and a recreated
              # reports topic reuses low offsets but its reports carry newer times. A report
              # without a usable time can only be told apart by its offset, until the ttl
              # drops the stored one.
              return if rejections.any? do |rejection|
                rejection[:offset] >= offset &&
                  (rejection[:dispatched_at] || 0.0) >= (dispatched_at || 0.0)
              end

              rejections << {
                process_id: process_id,
                offset: offset,
                dispatched_at: dispatched_at,
                errors: errors.first(MAX_REJECTION_ERRORS).to_h do |key, message|
                  [key.to_s, message.to_s]
                end,
                errors_count: errors.size,
                rejected_at: float_now
              }

              rejections.shift while rejections.size > MAX_REJECTIONS
            end

            # @return [Array<Hash, Float>] aggregated current stats value and time from which this
            #   aggregation comes from
            #
            # @note We return a copy, because we use the internal one to track state changes and
            #   unless we would return a copy, other aggregators could have this mutated in an
            #   unexpected way
            def stats
              state.fetch(:stats).dup
            end

            # Sets the dispatch time and returns the hash that can be shipped to the states topic
            #
            # @param _args [Object] extra parsing arguments (not used)
            # @return [Hash] Hash that we can use to ship states data to Kafka
            def to_h(*_args)
              state[:schema_version] = Schemas::CONSUMERS_STATES_VERSION
              state[:dispatched_at] = float_now
              state[:schema_state] = @schema_manager.to_s

              max_age = float_now - (::Karafka::Web.config.ttl / 1_000.0)
              rejections.select! { |rejection| rejection[:rejected_at] >= max_age }

              state
            end

            private

            # @return [Array<Hash>] recent rejected reports
            # @note States written before ingest validation do not have this key
            def rejections
              state[:rejected_reports] ||= []
            end

            # @return [Hash] hash with current state from Kafka
            def state
              @state ||= States::ConsumersState.current!
            end

            # Builds a fresh, per-call context shared across pipeline steps.
            #
            # @param report [Hash]
            # @param offset [Integer]
            # @return [Context]
            def context(report, offset)
              Context.new(
                state: state,
                active_reports: @active_reports,
                aggregated_from: @aggregated_from,
                report: report,
                offset: offset
              )
            end

            # Runs the full pipeline of steps, enriching the shared context in order.
            #
            # @param report [Hash]
            # @param offset [Integer]
            def run_pipeline(report, offset)
              ctx = context(report, offset)

              STEPS.each { |step_class| step_class.new(ctx).call }
            end
          end
        end
      end
    end
  end
end
