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
  let(:charts) { described_class.new({ seconds: samples }, :seconds, "group", "orders") }

  let(:samples) do
    [
      [1, { group: { orders: { lag_hybrid: 5, pace: 100, ls_offset_fd: 0 } } }],
      [2, { group: { orders: { lag_hybrid: 50, pace: 90, ls_offset_fd: 2_400 } } }],
      [3, { other: { orders: { lag_hybrid: 999, pace: 999, ls_offset_fd: 99_000 } } }],
      [4, { group: { orders: { lag_hybrid: 7, pace: 120, ls_offset_fd: 0 }, visits: { lag_hybrid: 1 } } }]
    ]
  end

  it "expect to have the lag of this topic and group only, with gaps where not reported" do
    assert_equal({ "lag" => [[1, 5], [2, 50], [3, nil], [4, 7]] }, JSON.parse(charts.lag))
  end

  it "expect to have LSO freezes in seconds" do
    assert_equal({ "max_lso" => [[1, 0], [2, 2], [3, nil], [4, 0]] }, JSON.parse(charts.max_lso))
  end

  it "expect the pace to never go down" do
    assert_equal({ "pace" => [[1, 100], [2, 100], [3, 100], [4, 120]] }, JSON.parse(charts.pace))
  end

  it "expect to summarize the period" do
    assert_equal(7, charts.current_lag)
    assert_equal(50, charts.highest_lag)
    refute_empty(charts)
  end

  describe "rates and catching up" do
    let(:samples) do
      points.map do |time, pace, lag|
        [time, pace ? { group: { orders: { lag_hybrid: lag, pace: pace, ls_offset_fd: 0 } } } : {}]
      end
    end

    let(:rates) { JSON.parse(charts.rates) }

    context "when consuming faster than producing" do
      let(:points) { [[0, 1_000, 900], [20, 1_200, 700], [40, 1_400, 500]] }

      it "expect to split the traffic and tell when the lag will be gone" do
        assert_equal([[0, nil], [20, 10.0], [40, 10.0]], rates["produced"])
        assert_equal([[0, nil], [20, 20.0], [40, 20.0]], rates["consumed"])
        assert_equal(50, charts.catch_up)
        assert_in_delta(10.0, charts.produced_speed)
        assert_in_delta(20.0, charts.consumed_speed)
      end
    end

    context "when some partitions are not reported for a moment" do
      let(:points) { [[0, 1_000, 10], [20, 400, 5], [40, 1_400, 10], [60, nil, nil], [80, 1_800, 10]] }

      it "expect to have gaps and no spikes" do
        assert_equal([[0, nil], [20, nil], [40, 10.0], [60, nil], [80, 10.0]], rates["produced"])
      end
    end

    context "when the topic was recreated" do
      let(:points) { [[0, 9_000, 0], [20, 100, 0], [40, 300, 0]] }

      it "expect to continue from the new offsets" do
        assert_equal([[0, nil], [20, nil], [40, 10.0]], rates["produced"])
      end
    end

    context "when the offsets were moved back" do
      let(:points) { [[0, 1_000, 0], [20, 1_200, 900]] }

      it "expect to have nothing consumed and still show what was produced" do
        assert_equal([[0, nil], [20, 10.0]], rates["produced"])
        assert_equal([[0, nil], [20, 0.0]], rates["consumed"])
      end
    end

    context "when the lag grows" do
      let(:points) { [[0, 1_000, 500], [20, 1_400, 800]] }

      it { assert_equal(:never, charts.catch_up) }
    end

    context "when the lag is stuck without any traffic" do
      let(:points) { [[0, 1_000, 500], [20, 1_000, 500]] }

      it { assert_equal(:never, charts.catch_up) }
    end

    context "when only the most recent messages are not consumed yet" do
      let(:points) { [[0, 1_000, 40], [20, 1_400, 45]] }

      it { assert_equal(:up_to_date, charts.catch_up) }
    end

    context "when there is no lag" do
      let(:points) { [[0, 1_000, 0], [20, 1_000, 0]] }

      it { assert_equal(:up_to_date, charts.catch_up) }
    end

    context "when the samples are too close to each other" do
      let(:points) { [[0, 1_000, 500], [5, 1_000, 400]] }

      it "expect not to guess" do
        assert_nil(charts.catch_up)
        assert_nil(charts.produced_speed)
        assert_nil(charts.consumed_speed)
      end
    end
  end

  context "when the topic was reported only once" do
    let(:samples) { [[1, { group: { orders: { lag_hybrid: 5 } } }], [2, {}]] }

    it { assert_empty(charts) }
  end
end
