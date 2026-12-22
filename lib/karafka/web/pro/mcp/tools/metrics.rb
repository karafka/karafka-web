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
      module Mcp
        module Tools
          # Historical metrics, the same as the charts of the Web UI dashboard
          class Metrics < Base
            include Listing

            # Time ranges of the metrics, as in the Web UI dashboard
            RANGES = Web::Ui::Controllers::Requests::Params::ALLOWED_RANGES

            private_constant :RANGES

            tool(
              "karafka_metrics",
              <<~TEXT.tr("\n", " ").strip,
                How the consumers did over time, to find when a problem started. "aggregated"
                holds [unix_time, value] samples over all processes: messages, batches, jobs,
                errors, retries and dead messages per sample, plus utilization, memory, processes,
                workers and listeners. "topics" holds, per consumer group and topic, the first,
                last, min and max of the lag (messages), the pace (sum of the partitions end
                offsets, so its growth is what was produced) and lso_freeze_ms (how long the last
                stable offset did not move), highest lag first. Give topic_name to also get all
                the samples of that topic.
              TEXT
              contract: Contracts::Metrics.new,
              properties: {
                range: {
                  type: "string",
                  enum: RANGES,
                  default: RANGES.first,
                  description: "Time range, named after its resolution: seconds is about 5 minutes " \
                    "(a sample per 5 seconds), minutes about an hour (per minute), hours about a " \
                    "day (per 30 minutes) and days about 19 days (per 8 hours)"
                }
              }.merge(GROUP_TOPICS_PROPERTIES)
            )

            # @return [Array(String, String)] Web UI request of the matching page
            def ui_request
              ["GET", "/dashboard"]
            end

            private

            # @return [Hash] metrics for the requested range
            def fetch
              range = @arguments.fetch(:range, RANGES.first)
              metrics = Web::Ui::Models::ConsumersMetrics.current!.to_h
              aggregated = Web::Ui::Models::Metrics::Aggregated.new(metrics.fetch(:aggregated))
              topics = Web::Ui::Models::Metrics::Topics.new(metrics.fetch(:consumer_groups))

              rows = topics.to_h.fetch(range.to_sym, {}).filter_map do |key, samples|
                topic_name, consumer_group_id = key.delete_suffix("]").split("[", 2)

                next unless listed?(consumer_group_id, topic_name)

                { consumer_group_id: consumer_group_id, topic_name: topic_name }.merge(details(samples))
              end

              {
                range: range,
                aggregated: aggregated.to_h.fetch(range.to_sym),
                **list(:topics, rows.sort_by { |row| -(row[:lag][:last] || -1) })
              }
            end

            # @param samples [Array<Array(Integer, Hash)>] times with the metrics of a topic
            # @return [Hash] summary of each metric, with all the samples when the agent asks for
            #   one topic. The samples of all the topics would not fit in the context of an agent
            def details(samples)
              data = {
                lag: summary(samples, :lag_hybrid),
                pace: summary(samples, :pace),
                lso_freeze_ms: summary(samples, :ls_offset_fd)
              }

              data[:samples] = samples if @arguments.key?(:topic_name)
              data
            end

            # @param samples [Array<Array(Integer, Hash)>] times with the metrics of a topic
            # @param name [Symbol] metric name
            # @return [Hash] first, last, lowest and highest value, without the gaps in reporting
            def summary(samples, name)
              values = samples.filter_map { |_time, metrics| metrics[name] }

              { first: values.first, last: values.last, min: values.min, max: values.max }
            end
          end
        end
      end
    end
  end
end
