# frozen_string_literal: true

module Karafka
  module Web
    module Ui
      module Models
        # Represents the active processes data
        # @note Active also includes processes stopped recently. We use it to provide better
        #   visibility via UI.
        module Processes
          class << self
            include ::Karafka::Core::Helpers::Time

            # Returns processes that are running or recently shutdown. It may also return processes
            # with incompatible schema.
            # @param state [State] current system state from which we can get processes metadata
            # @return [Array<Process>]
            def all(state)
              messages = fetch_reports(state)
              messages = squash_processes_data(messages, state[:processes])
              processes = messages.map(&:payload)
              evict_expired_processes(processes)
              processes = sort_processes(processes)
              processes.map { |process_hash| Process.new(process_hash) }
            end

            # Returns the active processes in an array and alongside of that the current state of
            # the system. We use those together in the UI and it would be expensive to pick it up
            # while we've already had it. Active means it is running (or recently shutdown) and
            # it has current schema. Basically any process about which we can reason
            #
            # @param state [State] current system state from which we can get processes metadata
            # @return [Array<Process>]
            def active(state)
              all(state).delete_if { |process| !process.schema_compatible? }
            end

            private

            # Fetches the relevant processes reports from the reports topic
            # @param state [State]
            # @return [Array<Hash>] array with deserialized processes reports
            def fetch_reports(state)
              processes = state[:processes]

              # Short track when no processes not to run a read when nothing will be given
              # This allows us to handle a case where we would load 10k of reports for nothing
              return [] if processes.empty?

              offsets = processes
                .values
                .map { |process| process[:offset] }
                .sort

              Lib::Admin.read_topic(
                ::Karafka::Web.config.topics.consumers.reports.name,
                0,
                # We set 10k here because we start from the latest offset of the reports, hence
                # we will never get this much. Do do not know however exactly how many reports
                # we may get as for some processes we may get few if the reporting interval
                # was bypassed by state changes in the processes
                10_000,
                offsets.first || -1
              )
            end

            # Collapses processes data and only keeps the most recent renderable report for given
            # process. Reports are checked newest first, so we deserialize and validate only until
            # we find one per process
            # @param processes [Array<Karafka::Messages::Message>]
            # @param registered [Hash] state processes data with the last accepted report offsets
            # @return [Array<Karafka::Messages::Message>] unique processes data
            #
            # @note Ingest reads the reports in offset order, so a report at or below the highest
            #   registered offset whose own offset is not registered was superseded, rejected or
            #   has expired: we skip it before its payload is read. A recreated reports topic
            #   restarts from offset 0 while the state still holds the old high offsets, so its
            #   reports sit below them but are newer than everything registered. The timestamp
            #   comparison keeps those visible; in a normal topic offsets and timestamps grow
            #   together, so it never weakens the skip.
            def squash_processes_data(processes, registered)
              seen = {}
              accepted = registered.each_value.to_h { |process| [process[:offset], true] }
              ingested_until = accepted.keys.max || -1
              last_ingested = processes.find { |message| message.offset == ingested_until }
              ingested_at = last_ingested && last_ingested.metadata.timestamp

              processes.reverse_each.select do |message|
                next false if seen.key?(message.key)
                # Ingest already decided on it: superseded, rejected or expired
                if ingested_at && message.metadata.timestamp
                  next false if message.offset <= ingested_until &&
                    !accepted.key?(message.offset) &&
                    message.metadata.timestamp <= ingested_at
                end
                next false unless usable?(message, registered)

                seen[message.key] = true
              end.reverse
            end

            # Tells whether a report message is usable for rendering its process
            # @param message [Karafka::Messages::Message]
            # @param registered [Hash] state processes data with the last accepted report offsets
            # @return [Boolean] can we use this report
            #
            # @note Ingest registers the offset of every report it accepts, so a current-schema
            #   report sitting at the registered offset of its process passed the ingest contract
            #   already and does not need revalidating on every page load. Older reports are
            #   migrated in memory before ingest accepts them while the UI reads the raw ones,
            #   so they are always checked.
            #
            # @note A state written before ingest started validating reports holds offsets of
            #   reports that were never validated. Trusting them matches what the UI showed
            #   before reports were validated at all: a process that sends a valid report
            #   heals with it, while a process whose reports ingest keeps rejecting shows its
            #   last registered report until the ttl evicts it, exactly like before this
            #   validation existed.
            def usable?(message, registered)
              report = message.payload

              if report.is_a?(Hash) && message.key &&
                  Tracking::Consumers::ReportSchema.current?(report[:schema_version])
                return true if registered.dig(message.key.to_sym, :offset) == message.offset
              end

              Tracking::Consumers::ReportSchema.renderable?(report)
            end

            # Removes processes that are no longer active. They may still be here because the state
            # may have a small lag but we want to compensate for it that way.
            # @param processes [Array<Hash>]
            # @return [Array<Hash>] only active processes data
            def evict_expired_processes(processes)
              max_ttl = ::Karafka::Web.config.ttl / 1_000
              now = float_now

              processes.delete_if do |details|
                now - details[:dispatched_at] > max_ttl
              end
            end

            # Ensures that we always return processes sorted by their id
            # @param processes [Array<Hash>]
            # @return [Array<Hash>] sorted processes data
            def sort_processes(processes)
              processes.sort_by { |consumer| consumer[:process].fetch(:id) }
            end
          end
        end
      end
    end
  end
end
