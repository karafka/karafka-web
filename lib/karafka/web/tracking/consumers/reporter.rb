# frozen_string_literal: true

module Karafka
  module Web
    module Tracking
      module Consumers
        # Reports the collected data about the process and sends it, so we can use it in the UI
        class Reporter < Tracking::Reporter
          # This mutex is shared between tracker and samplers so there is no case where metrics
          # would be collected same time tracker reports
          MUTEX = Mutex.new

          def initialize
            super
            # Move back so first report is dispatched fast to indicate, that the process is alive
            @tracked_at = monotonic_now - 10_000
            @report_contract = Consumers::Contracts::Report.new
            @error_contract = Tracking::Contracts::Error.new
          end

          # We never report in initializing phase because things are not yet fully configured
          # We never report in the initialized because server is not yet ready until Karafka is
          # fully running and some of the things like listeners are not yet available
          #
          # This method will also be `false` in case we are not running in `karafka server` or
          # in embedding, because in those cases Karafka does not go beyond the `initialized` phase
          #
          # @return [Boolean] are we able to report consumer state
          def active?
            # If we do not have a producer that we could use to report or it was closed, we cannot
            # and should not report
            return false unless super
            return false if ::Karafka::App.initializing?
            return false if ::Karafka::App.initialized?

            true
          end

          # Dispatches the current state from sampler to appropriate topics
          #
          # @param forced [Boolean] should we report bypassing the time frequency or should we
          #   report only in case we would not send the report for long enough time.
          def report(forced: false)
            # Do not even mutex if not needed
            return unless report?(forced)

            # We run this sampling before the mutex so sampling does not stop things in case
            # other threads would need this mutex. This can take up to 25ms and we do not want to
            # block during this time
            sampler.sample

            messages = nil

            # We aggregate all the data behind a mutex to make sure, we do not corrupt the already
            # aggregated data in a different thread
            MUTEX.synchronize do
              return unless report?(forced)

              @tracked_at = monotonic_now

              report = sampler.to_report

              @report_contract.validate!(report)

              process_id = report[:process][:id]

              # Report consumers statuses
              messages = [
                {
                  topic: ::Karafka::Web.config.topics.consumers.reports.name,
                  payload: Zlib::Deflate.deflate(Web::Json.generate(untag_report(report))),
                  key: process_id,
                  partition: 0,
                  headers: { "zlib" => "true" }
                }
              ]

              # Report errors that occurred (if any)
              messages += sampler.errors.map do |error|
                @error_contract.validate!(error)

                {
                  topic: Karafka::Web.config.topics.errors.name,
                  payload: Zlib::Deflate.deflate(Web::Json.generate(untag_error(error))),
                  # Always dispatch errors from the same process to the same partition
                  key: process_id,
                  headers: { "zlib" => "true" }
                }
              end

              # Clear the sampler so it tracks new state changes without previous once impacting
              # the data
              #
              # The clear happens before the dispatch below on purpose. If the dispatch keeps
              # failing, retaining the records would let errors accumulate without bound, so we
              # accept losing one window of tracking data over growing the error queue forever.
              sampler.clear
            end

            produce(messages)
          end

          # Reports bypassing frequency check. This can be used to report when state changes in the
          # process drastically. For example when process is stopping, we want to indicate this as
          # fast as possible in the UI, etc.
          def report!
            report(forced: true)
          end

          private

          # @param forced [Boolean] is this report forced. Forced means that as long as we can
          #   flush we will flush
          # @return [Boolean] Should we report or is it not yet time to do so
          def report?(forced)
            return false unless active?
            return true if forced

            (monotonic_now - @tracked_at) >= ::Karafka::Web.config.tracking.interval
          end

          # `Karafka::Core::Taggable::Tags#to_json` calls `Array#to_json`, which ActiveSupport
          # overrides and which fails with json 3, so tags are dispatched as arrays
          #
          # @param report [Hash] consumers report
          # @return [Hash] report with process and jobs tags as arrays
          def untag_report(report)
            report.merge(
              process: untag(report[:process]),
              jobs: report[:jobs].map { |job| untag(job) }
            )
          end

          # @param error [Hash] error report
          # @return [Hash] error with process and details tags as arrays
          def untag_error(error)
            error.merge(
              process: untag(error[:process]),
              details: untag(error[:details])
            )
          end

          # @param hash [Hash] hash that may hold tags under the `:tags` key
          # @return [Hash] hash with tags as an array
          def untag(hash)
            tags = hash[:tags]

            tags ? hash.merge(tags: tags.to_a) : hash
          end

          # @return [Object] sampler for the metrics
          def sampler
            @sampler ||= ::Karafka::Web.config.tracking.consumers.sampler
          end

          # Produces messages to Kafka.
          #
          # @param messages [Array<Hash>]
          #
          # @note We pick either sync or async dependent on number of messages. The trick here is,
          #   that we do not want to end up overloading the internal queue with messages in case
          #   someone has a lot of errors from processing or other errors. Producing sync will wait
          #   for the delivery, hence will slow things down a little bit. On the other hand during
          #   normal operations we should not have that many messages to dispatch and it should not
          #   slowdown any processing.
          def produce(messages)
            if messages.count >= sync_threshold
              ::Karafka::Web.producer.produce_many_sync(messages)
            else
              ::Karafka::Web.producer.produce_many_async(messages)
            end
          # Since we run this in a background thread, there may be a case upon shutdown, where the
          # producer is closed right before a potential dispatch. It is not worth dealing with this
          # and we can just safely ignore this
          rescue WaterDrop::Errors::ProducerClosedError
            nil
          # Raising here would abort the whole process, since the scheduler thread aborts on
          # exception, and instrumenting would feed the error back into the errors topic that may
          # be the thing failing, so we only log it
          rescue WaterDrop::Errors::ProduceError => e
            ::Karafka.logger.error("Failed to report consumers state: #{e.class} - #{e.message}")
          end

          # @return [Integer] min number of messages when we switch to sync flushing to slow things
          def sync_threshold
            @sync_threshold ||= ::Karafka::Web.config.tracking.consumers.sync_threshold
          end
        end
      end
    end
  end
end
