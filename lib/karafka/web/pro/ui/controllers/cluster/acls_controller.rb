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
          # Namespace for the cluster section controllers
          module Cluster
            # Cluster ACL rules listing (read-only)
            class AclsController < BaseController
              self.sortable_attributes = %w[
                resource_type
                resource_name
                resource_pattern_type
                principal
                host
                operation
                permission_type
              ].freeze

              self.filterable_attributes = %i[
                resource_type
                resource_name
                resource_pattern_type
                principal
                host
                operation
                permission_type
              ].freeze

              # Cluster state should always be fresh and not from cache
              before { cache.clear }

              # Lists the ACL rules of the cluster (read-only), paginated like the other growing
              # cluster listings.
              #
              # @note With the bundled librdkafka a cluster without an authorizer or a user not
              #   allowed to describe ACLs yields an empty list instead of a broker error, so the
              #   view shows one neutral message for all three empty cases and does not try to tell
              #   them apart (confluentinc/librdkafka#5654).
              def index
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
            end
          end
        end
      end
    end
  end
end
