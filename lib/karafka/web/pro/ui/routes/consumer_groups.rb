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
          # Manages the consumer groups related routes
          class ConsumerGroups < Base
            route do |r|
              r.on "consumer_groups" do
                # Consumer groups as the cluster sees them, including the ones the Web UI does not
                # manage or receive reports from. Group ids may hold any character, so they are
                # encoded as one path segment.
                controller = build(Controllers::ConsumerGroups::ConsumerGroupsController)

                r.on String do |group_id|
                  decoded_group_id = begin
                    URI.decode_uri_component(group_id)
                  rescue ArgumentError
                    raise Web::Errors::Ui::NotFoundError, group_id
                  end

                  r.get "overview" do
                    controller.overview(decoded_group_id)
                  end

                  r.get "members" do
                    controller.members(decoded_group_id)
                  end

                  r.get "topics" do
                    controller.topics(decoded_group_id)
                  end

                  r.on "topics", String do |topic_name|
                    offsets_controller = build(Controllers::ConsumerGroups::OffsetsController)

                    r.get "delete" do
                      offsets_controller.edit(decoded_group_id, topic_name)
                    end

                    r.delete "delete" do
                      offsets_controller.delete(decoded_group_id, topic_name)
                    end
                  end

                  r.get "offsets" do
                    controller.offsets(decoded_group_id)
                  end

                  # A bare consumer group path defaults to its overview. Unknown pages are 404s.
                  r.is do
                    r.redirect consumer_group_path(decoded_group_id)
                  end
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
