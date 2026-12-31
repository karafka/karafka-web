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
        module Helpers
          # Presentation helpers for the Pro-only aggregated Health view. They classify lag values
          # and per-row trouble state into row states so users can spot problems
          # at a glance. Lives in Pro (not the shared OSS helpers) because the Health view is
          # Pro-only, as is its `config.ui.health.lags` configuration.
          module HealthHelper
            # Human-readable labels for the per-topic health lenses (tabs), used in breadcrumbs so
            # each lens ends the trail with its own name (e.g. ... > default > Changes).
            LENS_LABELS = {
              overview: "Overview",
              trends: "Trends",
              lags: "Lags",
              offsets: "Offsets",
              changes: "Changes",
              cluster_lags: "Cluster Lags"
            }.freeze

            # @param lens [Symbol, String] the lens/action name (e.g. `:changes`)
            # @return [String] the label for that lens, falling back to a titleized name for any
            #   lens not in {LENS_LABELS}
            def health_lens_label(lens)
              LENS_LABELS.fetch(lens.to_sym) do
                lens.to_s.split("_").map(&:capitalize).join(" ")
              end
            end

            # Path to the aggregated topics list scoped to a single consumer group (used by the
            # drill-down breadcrumb and the consumer-group-only redirect). The group value is
            # URL-encoded because it can come straight from the URL path, so it cannot inject extra
            # query params.
            #
            # @param consumer_group_id [String] consumer group id to scope the topics list to
            # @return [String] the group-scoped topics list path
            def health_group_topics_path(consumer_group_id)
              value = Rack::Utils.escape(consumer_group_id)

              "#{root_path("health", "topics")}?filter[field]=consumer_group&filter[value]=#{value}"
            end

            # @param consumer_group_id [String] consumer group id
            # @param topic_name [String] name of the topic
            # @param lens [String, Symbol] per-topic lens (`overview`, `trends`, `lags`, `offsets`,
            #   `changes` or `cluster_lags`)
            # @return [String] path to the per-topic health lens
            def health_topic_path(consumer_group_id, topic_name, lens = "overview")
              health_path("topics", consumer_group_id, topic_name, lens)
            end

            # @return [String] path to the aggregated topics list sorted by total lag, worst first
            def health_topics_by_lag_path
              "#{root_path("health", "topics")}?sort=lag_hybrid+desc"
            end

            # @param speed [Numeric, nil] messages per second or nil when not known
            # @return [String] speed with its unit, whole numbers unless it is a slow topic
            def speed_label(speed)
              return "N/A" if speed.nil?

              speed = speed.round if speed >= 10

              "#{number_with_delimiter(speed, " ")} / s"
            end

            # @param catch_up [Integer, Symbol, nil] seconds, `:up_to_date`, `:never` or nil when
            #   not known
            # @return [String] estimated time needed to consume the whole lag
            def catch_up_label(catch_up)
              case catch_up
              when nil then "N/A"
              when :up_to_date then "Up to date"
              when :never then "Not catching up"
              when 0...60 then "under 1 min"
              when 60...7_200 then "about #{(catch_up / 60.0).round} min"
              when 7_200...172_800 then "about #{(catch_up / 3_600.0).round} h"
              else "about #{(catch_up / 86_400.0).round} days"
              end
            end

            # Explains that a chart shows only some of the topics and links to all of them
            #
            # @param criteria [String] what the topics are picked by
            # @param limit [Integer] how many topics the chart shows at most
            # @param count [Integer] how many topics there are
            # @return [String, nil] note html or nil when the chart shows all the topics
            def top_topics_note(criteria, limit, count)
              return if count <= limit

              "Top #{limit} of #{count} by #{criteria} &middot; " \
                "<a href=\"#{health_topics_by_lag_path}\">Show all</a>"
            end

            # @param consumer_group_id [String] consumer group id
            # @param topic_name [String] name of the topic
            # @return [String] path to the topic overview lens with partitions sorted by lag,
            #   worst first
            def health_overview_by_lag_path(consumer_group_id, topic_name)
              "#{health_topic_path(consumer_group_id, topic_name)}?sort=lag_hybrid+desc"
            end

            # @param consumer_group_id [String] consumer group id
            # @param topic_name [String] name of the topic
            # @return [String] path to the topic cluster lags lens with partitions sorted by lag,
            #   worst first
            def health_cluster_lags_by_lag_path(consumer_group_id, topic_name)
              "#{health_topic_path(consumer_group_id, topic_name, "cluster_lags")}?sort=lag+desc"
            end

            # Classifies a lag value against the configured high-lag threshold, for at-a-glance row
            # highlighting. The threshold marks an error; `warning_ratio` of it marks a warning.
            #
            # @param lag [Integer] a lag value (a partition's lag, or a topic's average lag)
            # @return [Symbol, nil] `:error`, `:warning` or nil (nil also for N/A / negative lags)
            def lag_severity(lag)
              return nil if lag.negative?

              lags = ::Karafka::Web.config.ui.health.lags

              return :error if lag >= lags.high_threshold
              return :warning if lag >= lags.high_threshold * lags.warning_ratio

              nil
            end

            # @param topic_stats [#measurable_count, #total_lag, #max_lag] an aggregated topic row
            #   (report or cluster)
            # @return [Boolean] true when the lag is concentrated on one (or few) partition(s)
            #   rather than spread evenly, that is the biggest single-partition lag is at least
            #   `config.ui.health.lags.skew_threshold`x the average of the *remaining* partitions.
            #   Only meaningful with more than one lagging partition and once the biggest lag
            #   clears `config.ui.health.lags.skew_lag_threshold` (so trivial imbalances are not
            #   flagged). An evenly lagging topic and a topic with one hot/stuck partition can
            #   share the same total lag, so this is what distinguishes them at a glance.
            def skewed?(topic_stats)
              lags = ::Karafka::Web.config.ui.health.lags

              return false if topic_stats.measurable_count < 2
              return false if topic_stats.max_lag < lags.skew_lag_threshold

              # Compared against the average of the other partitions rather than the average of
              # all of them. A self-inclusive average caps `max / avg` at the partition count, so
              # a topic with fewer partitions than the threshold could never be flagged however
              # lopsided it was - with the default threshold of 3 a two-partition topic stayed
              # unflagged even when one partition carried all of the lag.
              others_lag = topic_stats.total_lag - topic_stats.max_lag
              others_avg = others_lag.to_f / (topic_stats.measurable_count - 1)

              topic_stats.max_lag >= others_avg * lags.skew_threshold
            end

            # Row class for a topic known only from the lags reported by Kafka
            #
            # @param topic_stats [#avg_lag, #measurable_count, #max_lag] an aggregated topic row
            #   (report or cluster)
            # @param severities [Array<Symbol, nil>] severities of other things known about it
            # @return [String] row class
            def topic_lag_row_state(topic_stats, *severities)
              row_state(
                lag_severity(topic_stats.avg_lag),
                (:warning if skewed?(topic_stats)),
                *severities
              )
            end

            # Row class for a topic reported by consumers. On top of the lag it covers partitions
            # that are paused, have no data (so maybe nothing consumes them) or an LSO risk.
            #
            # @param topic_stats [Models::Health::AggregatedTopic]
            # @return [String] row class
            def topic_row_state(topic_stats)
              topic_lag_row_state(
                topic_stats,
                (:warning if topic_stats.paused_count.positive?),
                (:warning if topic_stats.no_data_count.positive?),
                badge_severity(lso_risk_state_badge(topic_stats))
              )
            end

            # Row class for a partition reported by a consumer. It covers the lag, the LSO risk, the
            # state of the process and pausing.
            #
            # @param details [::Karafka::Web::Ui::Models::Partition] partition information
            # @param process [::Karafka::Web::Ui::Models::Process] process with this partition.
            #   Needed only where the partition does not know it, like on the process pages.
            # @return [String] row class
            def partition_row_state(details, process: details.process)
              row_state(
                lag_severity(details.lag_hybrid),
                badge_severity(lso_risk_state_badge(details)),
                badge_severity(status_badge(process.status)),
                (:warning unless details.poll_state == "active")
              )
            end
          end
        end
      end
    end
  end
end
