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
          # Cluster details controller
          class ClusterController < BaseController
            # A single controller serves the nodes (index), broker config (show) and replication
            # listings, so the sortable set is the union of every column those tables expose
            self.sortable_attributes = %w[
              id
              name
              port
              value
              source
              default?
              read_only?
              synonym?
              sensitive?
              topic_name
              partition_id
              leader
              replica_count
              in_sync_replica_brokers
              broker_id
              broker_name
              leader_count
              leader_share
              follower_count
              replica_share
              out_of_sync_count
              role
              resource_type
              resource_name
              resource_pattern_type
              principal
              host
              operation
              permission_type
            ].freeze

            # Each action renders different columns, so we scope the filterable fields per action to
            # what it actually displays
            self.filterable_attributes = {
              index: %i[id name],
              show: %i[name value],
              replication: %i[topic_name],
              distribution: %i[broker_id broker_name],
              broker_partitions: %i[topic_name],
              acls: %i[
                resource_type
                resource_name
                resource_pattern_type
                principal
                host
                operation
                permission_type
              ]
            }.freeze

            # Cluster state should always be fresh and not from cache
            before { cache.clear }

            # Lists available brokers in the cluster
            def index
              @brokers = filter(sort(Models::Cluster::Broker.all))

              render
            end

            # Displays selected broker configuration
            #
            # @param broker_id [String]
            def show(broker_id)
              @broker = Models::Cluster::Broker.find(broker_id)

              @configs = filter(sort(@broker.configs))

              render
            end

            # List partitions replication details (same as OSS, plus Pro filtering)
            def replication
              @partitions, last_page = Paginators::Arrays.call(
                filter(sort(replication_partitions)),
                @params.current_page
              )

              paginate(@params.current_page, !last_page)

              render
            end

            # Shows how partitions are distributed across brokers (leader/replica counts and each
            # broker's share), so an imbalanced cluster - one broker leading far more partitions
            # than the rest - is visible at a glance.
            def distribution
              distribution = Models::Cluster::BrokerPartitionsDistribution.all(
                brokers: Models::Cluster::Broker.all,
                topics: displayable_topics
              )

              @distribution = filter(sort(distribution))

              render
            end

            # Drill-down of the distribution view: the individual partitions assigned to a single
            # broker, each with the broker's role (leader/follower) and whether it is in-sync.
            #
            # @param broker_id [String]
            def broker_partitions(broker_id)
              @broker = Models::Cluster::Broker.find(broker_id)

              assignments = Models::Cluster::BrokerPartitionsDistribution.partitions_for(
                broker_id: @broker.id,
                topics: displayable_topics
              )

              @partitions, last_page = Paginators::Arrays.call(
                filter(sort(assignments)),
                @params.current_page
              )

              paginate(@params.current_page, !last_page)

              render
            end

            # Lists the ACL rules of the cluster (read-only), paginated like the other growing
            # cluster listings.
            #
            # @note With the bundled librdkafka a cluster without an authorizer or a user not
            #   allowed to describe ACLs yields an empty list instead of a broker error, so the
            #   view shows one neutral message for all three empty cases and does not try to tell
            #   them apart (confluentinc/librdkafka#5654).
            def acls
              acls = cluster_acls
              @undecodable = acls.nil?

              @acls, last_page = Paginators::Arrays.call(
                filter(sort(acls || [])),
                @params.current_page
              )

              paginate(@params.current_page, !last_page)

              render
            end

            private

            # Fetches the cluster ACL rules for the ACLs listing.
            #
            # @return [Array<Models::Cluster::Acl>, nil] nil when at least one rule carries a
            #   resource type or operation librdkafka maps to UNKNOWN (0), for example a
            #   delegation-token or a user rule, because karafka cannot build a rule from that
            def cluster_acls
              Models::Cluster::Acl.all
            rescue ::Karafka::Errors::UnsupportedCaseError
              nil
            end

            # Expands the displayable cluster topics into one flat row per partition, which the
            # replication table renders, sorts, filters and paginates. Each row is a partition
            # carrying its topic (and topic name, so it can be sorted/filtered by name).
            #
            # @return [Array<Hash>] partition rows
            def replication_partitions
              displayable_topics.flat_map do |topic|
                topic[:partitions].map do |partition|
                  partition.merge(
                    topic: topic,
                    topic_name: topic.fetch(:topic_name)
                  )
                end
              end
            end

            # @return [Array<Hash>] cluster topics to display in an alphabetical order, with
            #   internal topics excluded unless the visibility config allows them
            def displayable_topics
              all = Web::Ui::Models::Cluster::Info
                .fetch
                .topics
                .sort_by { |topic| topic[:topic_name] }

              return all if ::Karafka::Web.config.ui.visibility.internal_topics

              all.reject { |topic| topic[:topic_name].start_with?("__") }
            end
          end
        end
      end
    end
  end
end
