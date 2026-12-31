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
  let(:charts) { described_class.new({ seconds: data }, :seconds) }
  let(:lags) { JSON.parse(charts.lags_hybrid) }
  let(:max_lso) { JSON.parse(charts.max_lso) }
  let(:pace) { JSON.parse(charts.pace) }

  # Lag and LSO freeze grow with the topic number, while the pace growth goes down with it
  let(:data) do
    Array.new(10) do |i|
      [
        "topic#{i}[group]",
        [
          [1, { lag_hybrid: i, pace: 1_000 * (i + 1), ls_offset_fd: 0 }],
          [2, { lag_hybrid: i * 10, pace: (1_000 * (i + 1)) + 100 - i, ls_offset_fd: i * 1_000 }]
        ]
      ]
    end.to_h
  end

  it "expect to have the total lag of all the topics first and then the most lagging ones" do
    assert_equal(["total sum", *9.downto(4).map { |i| "topic#{i}[group]" }], lags.keys)
    assert_equal([[1, 45], [2, 450]], lags["total sum"])
  end

  it "expect to have the topics with the longest LSO freezes" do
    assert_equal(9.downto(3).map { |i| "topic#{i}" }, max_lso.keys)
  end

  it "expect to have the topics that grew the most and not the biggest ones" do
    assert_equal((0..6).map { |i| "topic#{i}" }, pace.keys)
  end

  it "expect to count all the topics" do
    assert_equal(10, charts.lags_count)
    assert_equal(10, charts.topics_count)
  end

  context "when a topic started to be reported during the period" do
    before { data["late[group]"] = [[1, { pace: nil }], [2, { pace: 9_000_000 }]] }

    it "expect not to take its whole size as the growth" do
      refute_includes(pace.keys, "late")
    end
  end

  context "when a topic has no known values" do
    before { data["gone[group]"] = [[1, { lag_hybrid: nil }], [2, { lag_hybrid: nil }]] }

    it "expect to rank it as the last one" do
      refute_includes(lags.keys, "gone[group]")
    end
  end

  context "when a topic is consumed by two groups" do
    before { data["topic9[other]"] = data["topic9[group]"] }

    it "expect to count it once where groups do not matter" do
      assert_equal(11, charts.lags_count)
      assert_equal(10, charts.topics_count)
    end
  end

  context "when topics close to each other keep overtaking one another" do
    # @param now [Integer] time of the newest sample
    # @param period [Symbol]
    # @return [Array<String>] topics picked at that time
    def picked(now, period = :seconds)
      recent = Array.new(20) do |i|
        points = (now - 300).step(now, 5).map do |time|
          [time, { lag_hybrid: 1_000 + ((time * (i + 7) * 31) % 97), pace: 0, ls_offset_fd: 0 }]
        end

        ["topic#{i}[group]", points]
      end.to_h

      hourly = recent.transform_values { |points| [[now - 9_000, points.first.last], points.last] }

      JSON.parse(described_class.new({ seconds: recent, hours: hourly }, period).lags_hybrid).keys
    end

    it "expect to keep the same topics in the same order for a minute" do
      assert_equal(1, 6_000.step(6_055, 5).map { |now| picked(now) }.uniq.size)
      refute_equal(1, 6_000.step(6_600, 60).map { |now| picked(now) }.uniq.size)
    end
  end

  context "when a topic started to lag after the last sample of a longer period" do
    let(:charts) { described_class.new({ seconds: recent, hours: data }, :hours) }

    let(:recent) do
      data.transform_values { |_| [[5_990, { lag_hybrid: 0 }], [6_010, { lag_hybrid: 0 }]] }
        .merge("topic0[group]" => [[5_990, { lag_hybrid: 5_000 }], [6_010, { lag_hybrid: 5_000 }]])
    end

    it "expect to pick it" do
      assert_equal("topic0[group]", lags.keys[1])
    end
  end

  context "when there are no topics" do
    let(:data) { {} }

    it "expect to have only the empty total" do
      assert_equal({ "total sum" => [] }, lags)
      assert_empty(max_lso)
      assert_empty(pace)
    end
  end
end
