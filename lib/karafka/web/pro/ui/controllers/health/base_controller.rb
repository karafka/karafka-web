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
          module Health
            # Base controller for the health section controllers. Guards shared by more than one
            # health controller live here.
            class BaseController < Controllers::BaseController
              private

              # @param consumer_group_id [String]
              # @param topic_name [String] name of the topic
              # @return [Boolean] true when the topic is reported by a consumer in the given group.
              #   Scans the active processes directly and short-circuits, so we do not build (and
              #   throw away) the whole aggregated health tree just to answer a presence check.
              def reported_topic?(consumer_group_id, topic_name)
                state = Web::Ui::Models::ConsumersState.current!

                Models::Processes.active(state).any? do |process|
                  process.consumer_groups.any? do |consumer_group|
                    next false unless consumer_group.id == consumer_group_id

                    consumer_group.subscription_groups.any? do |subscription_group|
                      subscription_group.topics.any? { |topic| topic.name == topic_name }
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
end
