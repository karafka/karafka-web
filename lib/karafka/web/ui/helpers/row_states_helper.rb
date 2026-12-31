# frozen_string_literal: true

module Karafka
  module Web
    module Ui
      module Helpers
        # Marks table rows that need attention with a color line at their left edge.
        #
        # - `:error` (red) - broken, or the work is not getting done
        # - `:warning` (amber) - degraded, or not in its normal running state
        # - no line - all is good, or there is nothing to act on
        #
        # The worst severity of a row wins. A row has to show the reason as well (a badge or a
        # number), so the color is never the only hint. Where there is a badge, the severity comes
        # from it, so the two always agree.
        #
        # All rows have to use {#row_state}, directly or via a helper built on top of it.
        module RowStatesHelper
          # @param severities [Array<Symbol, nil>] severities of all the things that can be wrong
          #   with the row, nil for those that are fine
          # @return [String] row class for the worst of them or an empty string when all is good
          def row_state(*severities)
            return "status-row-error" if severities.include?(:error)
            return "status-row-warning" if severities.include?(:warning)

            ""
          end

          # @param badge [String] badge class recommended for a state
          # @return [Symbol, nil] severity of this state
          def badge_severity(badge)
            case badge
            when "badge-error" then :error
            when "badge-warning" then :warning
            end
          end

          # @param process [Ui::Models::Process]
          # @return [String] row class for a process that is shutting down or stopped
          def process_row_state(process)
            row_state(badge_severity(status_badge(process.status)))
          end

          # Marks partitions without a leader, as they cannot be used at all, and those with
          # replicas that are not in sync
          #
          # @param partition [Hash, Ui::Models::Partition] partition metadata
          # @return [String] row class
          def replication_row_state(partition)
            row_state(
              (:error if partition[:leader].negative?),
              (:warning if partition[:isrs].size < partition[:replicas].size)
            )
          end
        end
      end
    end
  end
end
