# frozen_string_literal: true

module Karafka
  module Web
    # Namespace encapsulating the components that process the states data. Reading the current
    # states from Kafka and storing them back goes through `States`, outside this namespace
    module Processing
      # Consumer used to squash and process statistics coming from particular processes, so this
      # data can be read and used. We consume this info overwriting the data we previously had
      # (if any)
      class Consumer < Karafka::BaseConsumer
        include ::Karafka::Core::Helpers::Time

        # Aggregates consumers state into a single current state representation
        def consume
          bootstrap!

          consumers_messages = messages.select do |message|
            message.payload.is_a?(Hash) && message.payload[:type] == "consumer"
          end

          # If there is even one incompatible message, we need to stop
          consumers_messages.each do |message|
            report = message.payload

            unless schema_version_readable?(report)
              reject(report, message.offset, { schema_version: "is invalid" })

              next
            end

            case @reports_schema_manager.call(message)
            when :current
              next unless accepted?(@report_contract, report, message.offset)
            when :newer
              @reports_schema_manager.invalidate!

              dispatch

              raise ::Karafka::Web::Errors::Processing::IncompatibleSchemaError
            # Older reports mean someone is in the middle of upgrade. Schema change related
            # upgrades always should happen without a rolling-upgrade. For such, since we cannot
            # reason about their statistics structure, we only track state, so we can provide
            # basic upgrade reporting details in the status page. All other data is rejected and
            # since in most cases this is intermediate due to rolling upgrades, this should not
            # significantly impact the state tracking and processing.
            when :older
              # Migrate old report format to current schema expectations (in-place)
              next unless migrated?(report, message.offset)
              next unless accepted?(@legacy_report_contract, report, message.offset)

              @state_aggregator.add_state(report, message.offset)

              next
            else
              raise ::Karafka::Errors::UnsupportedCaseError
            end

            # We need to run the aggregations on each message in order to compensate for
            # potential lags.
            @state_aggregator.add(report, message.offset)
            @metrics_aggregator.add_report(report)
            @metrics_aggregator.add_stats(@state_aggregator.stats)
            # Indicates that we had at least one report we used to enrich data
            # If there were no state changes, there is no reason to flush data. This can occur
            # when we had some messages but we skipped them for any reason on a first run
            @established = true

            # Optimize memory usage in pro
            message.clean! if Karafka.pro?
          end

          return unless periodic_flush?

          dispatch

          mark_as_consumed(messages.last)
        end

        # Flush final state on shutdown
        # @note A new instance that stops before it got reports from all the processes does not
        #   flush. Its reports are not marked as consumed, so the next instance replays them from
        #   the committed offset. Without one (first run, expired offsets) it starts from the latest
        #   reports, so the skipped ones are not aggregated and processes reappear on next report
        def shutdown
          return unless @established
          return unless warmed_up?

          dispatch
        end

        private

        # Prepares all the initial objects and ensures all the needed states are as expected
        # @note We do not run it in the `#initialize` anymore as `#initialize` happens before
        #   the work starts so errors there are handled differently. We want this initial setup
        #   to operate and fail (if needed) during messages consumption phase
        def bootstrap!
          return if @bootstrapped

          # Run the migrator on the assignment to make sure all our data is as expected
          # While users may run the CLI command this is a fail-safe for zero downtime deployments
          # It costs us two extra requests to Kafka topics as we migrate prior to fetching the
          # states to the aggregators but this is done on purpose not to mix those two contexts.
          Management::Migrator.new.call

          @flush_interval = ::Karafka::Web.config.processing.interval

          @reports_schema_manager = Consumers::SchemaManager.new
          @reports_migrator = Consumers::ReportsMigrator.new
          @state_aggregator = Consumers::Aggregators::State.new(@reports_schema_manager)
          @state_contract = Consumers::Contracts::State.new
          @report_contract = Consumers::Contracts::Report.new
          @legacy_report_contract = Consumers::Contracts::LegacyReport.new

          @metrics_aggregator = Consumers::Aggregators::Metrics.new
          @metrics_contract = Consumers::Contracts::Metrics.new

          # A new instance (e.g. after a rebalance) knows only the reports it has consumed so far,
          # so the current stats it computes would miss processes. One tracking interval gives
          # running processes time to report
          @warmed_up_at = monotonic_now + ::Karafka::Web.config.tracking.interval
          @flushed_at = @warmed_up_at - @flush_interval
          @established = false

          @bootstrapped = true
        end

        # Checks the report against an ingest contract. Reports may come from processes that do
        # not validate them before sending, and a malformed one must not reach the UI.
        #
        # @param contract [Web::Contracts::Base] contract to check the report with
        # @param report [Hash] consumer report
        # @param offset [Integer] offset of the report message
        # @return [Boolean] true if the report can be materialized
        def accepted?(contract, report, offset)
          result = contract.call(report)

          return true if result.success?

          reject(report, offset, result.errors)

          false
        end

        # @param report [Hash] consumer report
        # @return [Boolean] can the schema manager compare the report schema version. A missing
        #   version is readable, as it marks a legacy report.
        def schema_version_readable?(report)
          schema_version = report[:schema_version]

          return true if schema_version.nil?
          return false unless schema_version.is_a?(String)

          ::Gem::Version.correct?(schema_version)
        end

        # Runs the older schema migrations, which expect the Ruby report shape, so a malformed
        # report must not stop the processing
        #
        # @param report [Hash] consumer report with an older schema
        # @param offset [Integer] offset of the report message
        # @return [Boolean] true if the report was migrated
        def migrated?(report, offset)
          @reports_migrator.call(report)

          true
        rescue
          reject(report, offset, { schema_version: "report cannot be migrated" })

          false
        end

        # Records a rejected report, so the status page can flag it
        #
        # @param report [Hash] consumer report
        # @param offset [Integer] offset of the report message
        # @param errors [Hash] contract errors
        def reject(report, offset, errors)
          @state_aggregator.add_rejection(report, offset, errors)
          # The rejection is a state change we want to flush
          @established = true
        end

        # Flushes the state of the Web-UI to the DB
        def dispatch
          return unless @established

          materialize
          validate!
          flush
        end

        # @return [Boolean] did running processes have one tracking interval to report
        def warmed_up?
          monotonic_now >= @warmed_up_at
        end

        # @return [Boolean] is it time to persist the new current state
        def periodic_flush?
          (monotonic_now - @flushed_at) > @flush_interval
        end

        # Materializes the current state and metrics for flushing
        def materialize
          @state = @state_aggregator.to_h
          @metrics = @metrics_aggregator.to_h
        end

        # Ensures that the aggregated data complies with our schema expectation.
        # If you ever get to this place, this is probably a bug and you should report it.
        def validate!
          @state_contract.validate!(@state)
          @metrics_contract.validate!(@metrics)
        end

        # Persists the new current state by flushing it to Kafka
        def flush
          @flushed_at = monotonic_now

          States::Publisher.publish(
            @state,
            @metrics
          )
        end
      end
    end
  end
end
