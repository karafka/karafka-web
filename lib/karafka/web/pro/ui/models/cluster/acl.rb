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
        module Models
          module Cluster
            # Represents a single ACL rule of the cluster. The values are normalized to strings
            # because a rule may carry no principal or host, and a nil in a column would make the
            # sorter skip it, leaving that column unsortable.
            class Acl < Web::Ui::Lib::HashProxy
              class << self
                # @return [Array<Acl>] all ACL rules in the cluster, sorted so the listing order is
                #   stable across fetches
                def all
                  ::Karafka::Admin::Acl.all
                    .map do |acl|
                      new(
                        resource_type: acl.resource_type.to_s,
                        resource_name: acl.resource_name.to_s,
                        resource_pattern_type: acl.resource_pattern_type.to_s,
                        principal: acl.principal.to_s,
                        host: acl.host.to_s,
                        operation: acl.operation.to_s,
                        permission_type: acl.permission_type.to_s
                      )
                    end
                    .sort_by do |acl|
                      [
                        acl[:resource_type],
                        acl[:resource_name],
                        acl[:resource_pattern_type],
                        acl[:principal],
                        acl[:host],
                        acl[:operation],
                        acl[:permission_type]
                      ]
                    end
                end
              end
            end
          end
        end
      end
    end
  end
end
