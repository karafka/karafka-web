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
          module Metrics
            module Charts
              # Historical metrics of a single topic consumed by a given consumer group
              class Topic
                # Rates are counted over at least this many seconds, because consumers do not report
                # at exactly the same moments and shorter ones jump up and down
                RATE_SPAN = 15

                # Seconds of the most recent samples that tell the current speed
                SPEED_SPAN = 60

                # A lag that takes at most this many seconds to consume means being up to date
                UP_TO_DATE = 10

                private_constant :RATE_SPAN, :SPEED_SPAN, :UP_TO_DATE

                # @param consumer_groups [Hash] historical metrics of all the consumer groups
                # @param period [Symbol] period that we are interested in
                # @param consumer_group_id [String]
                # @param topic_name [String]
                def initialize(consumer_groups, period, consumer_group_id, topic_name)
                  @samples, @recent = [period, :seconds].map do |name|
                    consumer_groups.to_h.fetch(name).map do |time, groups|
                      [time, groups.dig(consumer_group_id.to_sym, topic_name.to_sym)]
                    end
                  end
                end

                # @return [Boolean] true when there is nothing to draw. One sample is not a trend.
                def empty?
                  @samples.count(&:last) < 2
                end

                # @return [String] JSON with the lag
                def lag
                  Web::Json.generate({ lag: series(:lag_hybrid) })
                end

                # @return [String] JSON with the longest LSO freeze in seconds
                def max_lso
                  Web::Json.generate({ max_lso: lso_series })
                end

                # @return [String] JSON with the high-watermarks sum
                #
                # @note It can only grow. A lower value means that some of the partitions were not
                #   reported (rebalances), so we keep the previous one then.
                def pace
                  highest = 0

                  points = series(:pace).map do |time, value|
                    highest = value if value && value > highest

                    [time, highest]
                  end

                  Web::Json.generate({ pace: points })
                end

                # @return [String] JSON with messages produced and consumed per second
                #
                # @note Consumed ones are those produced minus the change of the lag
                def rates
                  produced = []
                  consumed = []
                  complete = complete_samples(@samples)

                  @samples.each do |time, _|
                    current = complete[time]
                    previous = complete.values.reverse.find { |sample| sample[:time] <= time - RATE_SPAN }
                    rates = current && previous && rates_between(previous, current)

                    produced << [time, rates&.first]
                    consumed << [time, rates&.last]
                  end

                  Web::Json.generate({ produced: produced, consumed: consumed })
                end

                # @return [Integer, Symbol, nil] seconds until there is no lag at the speed of the
                #   last minute, `:up_to_date`, `:never` when the lag is not going down or nil when
                #   there is not enough data to tell
                def catch_up
                  previous, current = speed_samples
                  return if current.nil?
                  return :up_to_date if current[:lag].zero?
                  return if previous.nil?
                  return :up_to_date if consumed_speed && current[:lag] <= consumed_speed * UP_TO_DATE

                  elapsed = current[:time] - previous[:time]
                  gain = previous[:lag] - current[:lag]
                  gain.positive? ? (current[:lag] * elapsed / gain.to_f).ceil : :never
                end

                # @return [Float, nil] messages produced per second in the last minute, nil when
                #   not known
                def produced_speed
                  speeds&.first
                end

                # @return [Float, nil] messages consumed per second in the last minute, nil when
                #   not known
                def consumed_speed
                  speeds&.last
                end

                # @return [Integer] most recent lag, zero when unknown
                def current_lag
                  known(series(:lag_hybrid)).last || 0
                end

                # @return [Integer] highest lag in the period
                def highest_lag
                  known(series(:lag_hybrid)).max || 0
                end

                private

                # @return [Array<Hash, nil>] samples to count the current speed from. The first one
                #   is nil when they would be too close to each other.
                def speed_samples
                  samples = complete_samples(@recent).values
                  current = samples.last
                  return [nil, nil] if current.nil?

                  previous = samples.find { |sample| sample[:time] >= current[:time] - SPEED_SPAN }
                  previous = nil if current[:time] - previous[:time] < RATE_SPAN

                  [previous, current]
                end

                # @return [Array<Numeric>, nil] produced and consumed messages per second
                def speeds
                  previous, current = speed_samples

                  previous && rates_between(previous, current)
                end

                # Selects samples that rates can be counted from. When some partitions are not
                # reported (rebalances), the offsets go down and then back up, which is not traffic.
                # Offsets that never get back up mean that the topic was recreated.
                #
                # @param samples [Array<Array>] times with metrics
                # @return [Hash{Integer => Hash}] time, lag and offsets sum per time
                def complete_samples(samples)
                  known = samples.filter_map do |time, metrics|
                    next unless metrics && metrics[:pace] && metrics[:lag_hybrid]

                    { time: time, lag: metrics[:lag_hybrid], pace: metrics[:pace] }
                  end

                  highest_later = 0
                  upcoming = known.reverse.map do |sample|
                    highest_later = [highest_later, sample[:pace]].max
                  end.reverse

                  highest = 0

                  complete = known.each_with_index.filter_map do |sample, index|
                    next if sample[:pace] < highest && upcoming[index] >= highest

                    highest = sample[:pace]
                    [sample[:time], sample]
                  end

                  complete.to_h
                end

                # @param previous [Hash] earlier sample
                # @param current [Hash] later sample
                # @return [Array<Numeric>, nil] produced and consumed messages per second, nil when
                #   the topic was recreated in between
                def rates_between(previous, current)
                  elapsed = current[:time] - previous[:time]
                  produced = current[:pace] - previous[:pace]
                  # Negative when the offsets were moved back, nothing was consumed then
                  consumed = [produced - (current[:lag] - previous[:lag]), 0].max

                  return if elapsed <= 0 || produced.negative?

                  [produced, consumed].map { |count| (count / elapsed.to_f).round(1) }
                end

                # @param name [Symbol] name of the metric
                # @return [Array<Array>] times with values, nil where the topic was not reported
                def series(name)
                  @samples.map { |time, metrics| [time, metrics && metrics[name]] }
                end

                # @return [Array<Array>] LSO freezes in seconds, they are reported in milliseconds
                def lso_series
                  series(:ls_offset_fd).map { |time, value| [time, value && (value / 1_000.0).round] }
                end

                # @param points [Array<Array>]
                # @return [Array<Numeric>] values without the gaps
                def known(points)
                  points.filter_map(&:last)
                end
              end
            end
          end
        end
      end
    end
  end
end
