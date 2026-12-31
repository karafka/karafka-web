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
          # Pro models related to the historical metrics
          module Metrics
            # Pro models for the presentation of charts
            module Charts
              # Topics charts narrowed down to the topics that matter the most in the given period.
              # With more topics than colors a chart is not readable: lines share colors, the legend
              # does not fit and most of the lines overlap at the bottom. Each topic has all of its
              # charts on its Health trends page.
              class TopTopics < Web::Ui::Models::Metrics::Charts::Topics
                # Lines on a chart, as many as there are chart colors
                LIMIT = 7

                # Name of the line with the lag of all the topics
                TOTAL = "total sum"

                # We pick the topics once per this many seconds. Topics close to each other would
                # otherwise keep replacing one another on each refresh.
                STEP = 60

                # Part of the most recent period (in seconds) that does not expire within a step
                WINDOW = 240

                private_constant :TOTAL, :STEP, :WINDOW

                # @param topics_data [Hash] topics metrics of all the periods
                # @param period [Symbol] period that we are interested in
                def initialize(topics_data, period)
                  super
                  @period = period
                  @recent = topics_data.to_h.fetch(:seconds)
                end

                # @return [Integer] number of consumed topics, counted per consumer group
                def lags_count
                  @data.size
                end

                # @return [Integer] number of topics, no matter how many groups consume them
                def topics_count
                  @data.keys.map { |name| name.split("[").first }.uniq.size
                end

                # @return [Integer] how many topics a chart can show
                def limit
                  LIMIT
                end

                # @return [Integer] how many topics the lags chart can show next to the total
                def lags_limit
                  LIMIT - 1
                end

                private

                # @param data [Hash] topics metrics of a period
                # @return [Hash{String => Array}] total lag and the topics with the highest lag
                def lags_hybrid_series(data = @data)
                  series = super
                  total = series.delete(TOTAL)

                  { TOTAL => total }.merge(top(series, super(@recent), lags_limit, &:max))
                end

                # @param data [Hash] topics metrics of a period
                # @return [Hash{String => Array}] topics with the longest LSO freezes
                def max_lso_series(data = @data)
                  top(super, super(@recent), LIMIT, &:max)
                end

                # @param data [Hash] topics metrics of a period
                # @return [Hash{String => Array}] topics that grew the most in the period. Their
                #   size alone does not tell if anything is still being produced to them.
                def pace_series(data = @data)
                  top(super, super(@recent), LIMIT) do |values|
                    # Zeros at the beginning mean no data yet and not an empty topic
                    values.last - (values.find(&:positive?) || 0)
                  end
                end

                # @param series [Hash{String => Array}] all the series of the period
                # @param recent [Hash{String => Array}] the same series from the last minutes.
                #   Longer periods have samples too rarely to tell what is going on right now.
                # @param limit [Integer] how many to keep
                # @yieldparam values [Array<Numeric>] known values of a series
                # @yieldreturn [Numeric] rank of the series
                # @return [Hash{String => Array}] highest ranked series first, by name when equal
                def top(series, recent, limit)
                  known = settled(series, recent)
                  # Not even one full step of data, so we use what we have
                  known = series.transform_values { |points| points.filter_map(&:last) } if known.empty?

                  ranked = series.sort_by do |name, _|
                    values = known[name]

                    [values.to_a.empty? ? 0 : -yield(values), name]
                  end

                  ranked.first(limit).to_h
                end

                # Selects values that stay the same until the next step starts
                #
                # @param series [Hash{String => Array}] all the series of the period
                # @param recent [Hash{String => Array}] the same series from the last minutes
                # @return [Hash{String => Array<Numeric>}] non-empty values of the series
                def settled(series, recent)
                  newest = recent.values.filter_map { |points| points.last&.first }.max.to_i
                  step = newest - (newest % STEP)

                  series.keys.to_h do |name|
                    points = recent.fetch(name, []).select { |time, _| time >= step - WINDOW }
                    points = series[name] + points unless @period == :seconds

                    [name, points.select { |time, _| time <= step }.filter_map(&:last)]
                  end.reject { |_, values| values.empty? }
                end
              end
            end
          end
        end
      end
    end
  end
end
