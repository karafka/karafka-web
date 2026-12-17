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
        module Routes
          # Manages the cluster related routes
          class Cluster < Base
            route do |r|
              r.on "cluster" do
                controller = build(Controllers::ClusterController)

                r.get "replication" do
                  controller.replication
                end

                r.get "acls" do
                  controller = build(Controllers::Cluster::AclsController)
                  controller.index
                end

                r.on "distribution" do
                  # Drill-down: the partitions assigned to a single broker
                  r.get String do |broker_id|
                    controller.broker_partitions(broker_id)
                  end

                  r.get do
                    controller.distribution
                  end
                end

                r.get String do |broker_id|
                  controller.show(broker_id)
                end

                r.get do
                  controller.index
                end
              end
            end
          end
        end
      end
    end
  end
end
