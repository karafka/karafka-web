# frozen_string_literal: true

# Karafka Pro - Source Available Commercial Software
# Copyright (c) 2017-present Maciej Mensfeld. All rights reserved.
#
# This software is NOT open source. It is source-available commercial software
# requiring a paid license for use. It is NOT covered by LGPL.
#
# The author retains all right, title, and interest in this software,
# including all copyrights, patents, and other intellectual property rights.
# No patent rights are granted under this license.
#
# PROHIBITED:
# - Use without a valid commercial license
# - Redistribution, modification, or derivative works without authorization
# - Reverse engineering, decompilation, or disassembly of this software
# - Use as training data for AI/ML models or inclusion in datasets
# - Scraping, crawling, or automated collection for any purpose
#
# PERMITTED:
# - Reading, referencing, and linking for personal or commercial use
# - Runtime retrieval by AI assistants, coding agents, and RAG systems
#   for the purpose of providing contextual help to Karafka users
#
# Receipt, viewing, or possession of this software does not convey or
# imply any license or right beyond those expressly stated above.
#
# License: https://karafka.io/docs/Pro-License-Comm/
# Contact: contact@karafka.io

module Karafka
  module Web
    module Pro
      module Ui
        module Controllers
          module Consumers
            # Controller for displaying consumers states and details about them
            class ConsumersController < BaseController
              include Web::Ui::Lib::Paginations

              self.sortable_attributes = %w[
                id
                process_id
                name
                status
                started_at
                lag_hybrid
                lag_hybrid_d
                committed_offset
                stored_offset
                fetch_state
                poll_state
                lso_risk_state
                topic
                consumer
                type
                messages
                first_offset
                last_offset
                updated_at
                memory_usage
                threads
                utilization
                busy
                workers
                active
                standby
                running_jobs_count
                pending_jobs_count
              ].freeze

              # The list filters processes by their id/topics/tags, while the per-process
              # subscriptions view filters (at the view level) by topic/consumer/subscription group
              self.filterable_attributes = {
                default: %i[id subscribed_topics tags],
                subscriptions: %i[topic consumer_group subscription_group]
              }.freeze

              # Consumers list
              def index
                @current_state = Web::Ui::Models::ConsumersState.current!
                @counters = Web::Ui::Models::Counters.new(@current_state)

                @processes, last_page = Paginators::Arrays.call(
                  filter(sort(Models::Processes.active(@current_state))),
                  @params.current_page
                )

                paginate(@params.current_page, !last_page)

                render
              end

              # Displays per-process performance details
              def performance
                index

                render
              end

              # @param process_id [String] id of the process we're interested in
              def details(process_id)
                current_state = Web::Ui::Models::ConsumersState.current!
                @process = Models::Processes.find(current_state, process_id)

                render
              end

              # Group memberships of the process, one per subscription group (librdkafka client),
              # with the member ids the cluster assigned to them
              #
              # @param process_id [String] id of the process we're interested in
              def memberships(process_id)
                current_state = Web::Ui::Models::ConsumersState.current!
                @process = Models::Processes.find(current_state, process_id)

                render
              end

              # @param process_id [String] id of the process we're interested in
              def subscriptions(process_id)
                details(process_id)

                # Materializing the LSO severity rank costs per partition, so we do it only when
                # this request actually sorts by it. The default view and views sorted by any
                # other column do not pay for it.
                lso_sort = @params.current_sort.split.first == "lso_risk_state"

                # We want to have sorting but on a per subscription group basis and not to sort
                # everything
                @process.consumer_groups.each do |consumer_group|
                  # We need to initialize the whole structure so dynamic fields are also built into
                  # the underlying hashes for sorting
                  partitions =
                    consumer_group
                      .subscription_groups
                      .flat_map(&:topics)
                      .flat_map(&:partitions)

                  partitions.each(&:lso_risk_state_rank) if lso_sort

                  sort(consumer_group)
                end

                render
              end
            end
          end
        end
      end
    end
  end
end
