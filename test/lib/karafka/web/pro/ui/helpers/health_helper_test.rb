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

describe_current do
  include described_class
  include Karafka::Web::Ui::Helpers::BadgesHelper
  include Karafka::Web::Ui::Helpers::PartitionsHelper
  include Karafka::Web::Ui::Helpers::RowStatesHelper
  include Karafka::Web::Ui::Helpers::FormattingHelper
  include Karafka::Web::Ui::Helpers::PathsHelper
  include Karafka::Web::Pro::Ui::Helpers::PathsHelper

  # The path builders read the mount point from the Rack env (set by the app at runtime)
  def env
    { "SCRIPT_NAME" => "/karafka" }
  end

  describe "#health_group_topics_path" do
    it "builds the topics path scoped to the consumer group" do
      assert_equal(
        "/karafka/health/topics?filter[field]=consumer_group&filter[value]=app",
        health_group_topics_path("app")
      )
    end

    it "URL-encodes the consumer group value so it cannot inject extra query params" do
      result = health_group_topics_path("evil&injected=1")

      assert_includes(result, "filter[value]=evil%26injected%3D1")
      refute_includes(result, "evil&injected=1")
    end
  end

  describe "#health_topic_path" do
    it "builds the topic overview path by default" do
      assert_equal("/karafka/health/topics/app/orders/overview", health_topic_path("app", "orders"))
    end

    it "encodes the consumer group id as one path segment" do
      assert_equal(
        "/karafka/health/topics/a%20b%2Fc%3Fd/orders/lags",
        health_topic_path("a b/c?d", "orders", "lags")
      )
    end

    it "accepts the lens as a symbol" do
      assert_equal("/karafka/health/topics/app/orders/lags", health_topic_path("app", "orders", :lags))
    end
  end

  describe "#health_topics_by_lag_path" do
    it "builds the topics path sorted by total lag, worst first" do
      assert_equal("/karafka/health/topics?sort=lag_hybrid+desc", health_topics_by_lag_path)
    end
  end

  describe "#health_overview_by_lag_path" do
    it "builds the topic overview path sorted by lag, worst first" do
      assert_equal(
        "/karafka/health/topics/app/orders/overview?sort=lag_hybrid+desc",
        health_overview_by_lag_path("app", "orders")
      )
    end

    it "encodes the consumer group id as one path segment" do
      assert_equal(
        "/karafka/health/topics/a%23b/orders/overview?sort=lag_hybrid+desc",
        health_overview_by_lag_path("a#b", "orders")
      )
    end
  end

  describe "#health_cluster_lags_by_lag_path" do
    it "builds the topic cluster lags path sorted by lag, worst first" do
      assert_equal(
        "/karafka/health/topics/app/orders/cluster_lags?sort=lag+desc",
        health_cluster_lags_by_lag_path("app", "orders")
      )
    end

    it "encodes the consumer group id as one path segment" do
      assert_equal(
        "/karafka/health/topics/a%23b/orders/cluster_lags?sort=lag+desc",
        health_cluster_lags_by_lag_path("a#b", "orders")
      )
    end
  end

  describe "#health_lens_label" do
    it { assert_equal("Overview", health_lens_label(:overview)) }
    it { assert_equal("Lags", health_lens_label(:lags)) }
    it { assert_equal("Offsets", health_lens_label(:offsets)) }
    it { assert_equal("Changes", health_lens_label(:changes)) }
    it { assert_equal("Cluster Lags", health_lens_label(:cluster_lags)) }

    it "accepts a string too" do
      assert_equal("Changes", health_lens_label("changes"))
    end

    it "falls back to a titleized name for an unknown lens" do
      assert_equal("Some Lens", health_lens_label(:some_lens))
    end
  end

  # Default config.ui.health.lags: high_threshold 10_000, warning_ratio 0.5 (warning at 5_000)
  describe "#lag_severity" do
    it { assert_nil(lag_severity(-1)) }
    it { assert_nil(lag_severity(0)) }
    it { assert_nil(lag_severity(4_999)) }
    it { assert_equal(:warning, lag_severity(5_000)) }
    it { assert_equal(:warning, lag_severity(9_999)) }
    it { assert_equal(:error, lag_severity(10_000)) }
    it { assert_equal(:error, lag_severity(1_000_000)) }

    context "when the warning_ratio is customized" do
      before { ::Karafka::Web.config.ui.health.lags.warning_ratio = 0.25 }

      after { ::Karafka::Web.config.ui.health.lags.warning_ratio = 0.5 }

      it { assert_nil(lag_severity(2_499)) }
      it { assert_equal(:warning, lag_severity(2_500)) }
      it { assert_equal(:error, lag_severity(10_000)) }
    end
  end

  describe "#skewed?" do
    def stats(measurable_count:, total_lag:, max_lag:)
      obj = Object.new
      obj.define_singleton_method(:measurable_count) { measurable_count }
      obj.define_singleton_method(:total_lag) { total_lag }
      obj.define_singleton_method(:max_lag) { max_lag }
      obj
    end

    it "is not skewed when the lag is evenly spread" do
      # [1_000, 1_000, 1_000] -> others average 1_000, max is 1x that
      refute(skewed?(stats(measurable_count: 3, total_lag: 3_000, max_lag: 1_000)))
    end

    it "is skewed when the lag is concentrated on one partition" do
      # [9_100, 300, 300, 300] -> others average 300, well over the default 3x threshold
      assert(skewed?(stats(measurable_count: 4, total_lag: 10_000, max_lag: 9_100)))
    end

    it "is skewed when one partition carries all of the lag of a two-partition topic" do
      # The case the self-inclusive average could never flag: [100_000, 0] has an overall average
      # of 50_000, so max/avg is 2 and the default 3x threshold was unreachable no matter how
      # lopsided the split. Against the other partition (0) it is unambiguously skewed.
      assert(skewed?(stats(measurable_count: 2, total_lag: 100_000, max_lag: 100_000)))
    end

    it "is not skewed with fewer than two measurable partitions" do
      refute(skewed?(stats(measurable_count: 1, total_lag: 10_000, max_lag: 10_000)))
    end

    it "is not skewed when there is no lag at all" do
      refute(skewed?(stats(measurable_count: 3, total_lag: 0, max_lag: 0)))
    end

    it "is not skewed when the biggest lag is below the skew lag threshold" do
      # [900, 1, 1, 1] is lopsided, but 900 is below the default 1_000 threshold: noise
      refute(skewed?(stats(measurable_count: 4, total_lag: 903, max_lag: 900)))
    end

    it "is not skewed when the imbalance is below the threshold" do
      # [2_400, 1_800, 1_800] -> others average 1_800, max is 1.33x that, below the default 3x
      refute(skewed?(stats(measurable_count: 3, total_lag: 6_000, max_lag: 2_400)))
    end

    context "when the skew threshold is lowered via config" do
      before { ::Karafka::Web.config.ui.health.lags.skew_threshold = 2 }

      after { ::Karafka::Web.config.ui.health.lags.skew_threshold = 3 }

      it "flags a distribution that the default threshold leaves alone" do
        # [4_000, 1_000, 1_000] -> others average 1_000, max is 4x that
        assert(skewed?(stats(measurable_count: 3, total_lag: 6_000, max_lag: 4_000)))
      end
    end

    context "when the skew lag threshold is raised via config" do
      before { ::Karafka::Web.config.ui.health.lags.skew_lag_threshold = 100_000 }

      after { ::Karafka::Web.config.ui.health.lags.skew_lag_threshold = 1_000 }

      it "does not flag a distribution whose biggest lag is below the raised threshold" do
        refute(skewed?(stats(measurable_count: 4, total_lag: 10_000, max_lag: 9_100)))
      end
    end
  end

  describe "#topic_lag_row_state" do
    # `topic_lag_row_state` classifies on `avg_lag` and calls the real `skewed?`, which reads
    # `measurable_count`/`total_lag`/`max_lag` - so the stub exposes both. `total_lag` defaults to
    # `avg_lag * measurable_count` so the numbers stay a self-consistent distribution. The defaults
    # describe an unskewed topic.
    def topic_stub(avg_lag:, max_lag: 0, measurable_count: 1, total_lag: nil)
      total_lag ||= avg_lag * measurable_count

      obj = Object.new
      obj.define_singleton_method(:avg_lag) { avg_lag }
      obj.define_singleton_method(:max_lag) { max_lag }
      obj.define_singleton_method(:measurable_count) { measurable_count }
      obj.define_singleton_method(:total_lag) { total_lag }
      obj
    end

    # An unskewed topic with a low average lag (below the warning threshold)
    def healthy_stub
      topic_stub(avg_lag: 10)
    end

    # [9_000, 100, 100, 100]: skewed (max is 90x the 100 others-average) while the 2_325 average
    # stays below the warning threshold, so only the skew can produce a status here
    def skewed_stub
      topic_stub(avg_lag: 2_325, max_lag: 9_000, measurable_count: 4, total_lag: 9_300)
    end

    it "flags high average lag as an error" do
      assert_equal("status-row-error", topic_lag_row_state(topic_stub(avg_lag: 10_000)))
    end

    it "flags medium average lag as a warning" do
      assert_equal("status-row-warning", topic_lag_row_state(topic_stub(avg_lag: 5_000)))
    end

    it "flags a skewed topic as a warning even when the average lag is low" do
      assert_equal("status-row-warning", topic_lag_row_state(skewed_stub))
    end

    it "takes other severities into account" do
      assert_equal("status-row-warning", topic_lag_row_state(healthy_stub, nil, :warning))
      assert_equal("status-row-error", topic_lag_row_state(healthy_stub, :error))
    end

    it "keeps error precedence over a skew warning" do
      # [40_000, 0]: avg_lag 20_000 is a high-lag error, and it is genuinely skewed too, so this
      # asserts the error wins over the skew warning
      assert_equal(
        "status-row-error",
        topic_lag_row_state(
          topic_stub(avg_lag: 20_000, max_lag: 40_000, measurable_count: 2, total_lag: 40_000)
        )
      )
    end

    it "returns no class for a healthy topic" do
      assert_equal("", topic_lag_row_state(healthy_stub))
    end
  end

  describe "#topic_row_state" do
    def topic(details = {})
      stub(
        { avg_lag: 1, max_lag: 1, measurable_count: 1, total_lag: 1, paused_count: 0,
          no_data_count: 0, lso_risk_state: :active }.merge(details)
      )
    end

    it "marks a topic with anything wrong" do
      assert_equal("", topic_row_state(topic))
      assert_equal("status-row-warning", topic_row_state(topic(paused_count: 1)))
      assert_equal("status-row-warning", topic_row_state(topic(no_data_count: 1)))
      assert_equal("status-row-warning", topic_row_state(topic(lso_risk_state: :at_risk)))
      assert_equal("status-row-error", topic_row_state(topic(lso_risk_state: :stopped)))
      assert_equal("status-row-error", topic_row_state(topic(avg_lag: 10_000, paused_count: 1)))
    end
  end

  describe "#partition_row_state" do
    def row(lag: 0, status: "running", poll_state: "active", lso: :active)
      partition_row_state(
        stub(lag_hybrid: lag, poll_state: poll_state, lso_risk_state: lso, process: stub(status: status))
      )
    end

    it "does not mark a healthy one" do
      assert_equal("", row)
      # Lag that is not known yet
      assert_equal("", row(lag: -1))
    end

    it "marks as a warning when it needs attention" do
      assert_equal("status-row-warning", row(lag: 5_000))
      assert_equal("status-row-warning", row(poll_state: "paused"))
      assert_equal("status-row-warning", row(status: "quiet"))
      assert_equal("status-row-warning", row(lso: :at_risk))
    end

    it "marks as an error when the work is not getting done, no matter what else is wrong" do
      assert_equal("status-row-error", row(lag: 10_000, poll_state: "paused"))
      assert_equal("status-row-error", row(status: "stopped", poll_state: "paused"))
      assert_equal("status-row-error", row(lso: :stopped, lag: 5_000))
    end

    it "uses the given process when the partition does not know its own" do
      details = stub(lag_hybrid: 0, poll_state: "active", lso_risk_state: :active)

      assert_equal(
        "status-row-warning",
        partition_row_state(details, process: stub(status: "quieting"))
      )
    end
  end

  describe "#speed_label" do
    it "keeps the fraction only for slow topics" do
      assert_equal("N/A", speed_label(nil))
      assert_equal("0.4 / s", speed_label(0.4))
      assert_equal("1\u00A0235 / s", speed_label(1_234.6))
    end
  end

  describe "#catch_up_label" do
    it "picks a unit that fits the estimate" do
      {
        nil => "N/A",
        :up_to_date => "Up to date",
        :never => "Not catching up",
        30 => "under 1 min",
        720 => "about 12 min",
        10_800 => "about 3 h",
        259_200 => "about 3 days"
      }.each { |catch_up, label| assert_equal(label, catch_up_label(catch_up)) }
    end
  end
end
