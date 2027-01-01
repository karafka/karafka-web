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
            # Lag, LSO freezes and pace charts of a single topic over time, drilled down from the
            # aggregated {TopicsController} views.
            class TrendsController < BaseController
              # Charts with the lag, LSO freezes and pace of a single topic over time. They come
              # from the historical metrics, so they work also when no consumer is running.
              #
              # @param consumer_group_id [String]
              # @param topic_name [String] name of the topic
              def show(consumer_group_id, topic_name)
                @consumer_group_id = consumer_group_id
                @topic_name = topic_name

                @charts = Models::Metrics::Charts::Topic.new(
                  Web::Ui::Models::ConsumersMetrics.current!.to_h.fetch(:consumer_groups),
                  @params.current_range,
                  consumer_group_id,
                  topic_name
                )

                if @charts.empty? && !reported_topic?(consumer_group_id, topic_name)
                  not_found!(topic_name)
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
