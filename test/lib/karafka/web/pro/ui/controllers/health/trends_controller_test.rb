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
  let(:app) { Karafka::Web::Pro::Ui::App }

  let(:trends_path) { "health/topics/example_app6_app/default/trends" }

  describe "#show" do
    it "expect to draw the charts of the topic" do
      get trends_path

      assert_ok
      assert_body(breadcrumbs)
      assert_body("Topic default in example_app6_app")
      assert_body("Current lag")
      assert_body("Time to catch up")
      refute_body("Longest LSO freeze")

      %w[topic-lag topic-rates topic-pace topic-max-lso].each do |chart_id|
        assert_body(%(id="#{chart_id}-chart"))
      end
    end

    it "expect to link all the time ranges of this page" do
      get trends_path

      %w[seconds minutes hours days].each do |range|
        assert_body(%(href="/#{trends_path}?range=#{range}"))
      end
    end

    it "expect the last breadcrumb to link to this lens and read Trends" do
      get trends_path

      crumbs = body[%r{<div class="breadcrumbs">.*?</ul>}m]

      assert_includes(crumbs, %(href="/#{trends_path}">))
      assert_includes(crumbs, "Trends")
    end

    it "expect not to find a topic that is neither in the metrics nor reported" do
      get "health/topics/example_app6_app/not-existing/trends"

      assert_equal(404, status)
    end

    it "expect not to find a topic of a consumer group that does not consume it" do
      get "health/topics/not-existing/default/trends"

      assert_equal(404, status)
    end

    context "when the topic has no data in the range" do
      it "expect to render the empty state for a reported topic instead of a 404" do
        get "#{trends_path}?range=days"

        assert_ok
        assert_body("not enough data in this time range")
        refute_body("topic-lag-chart")
      end
    end
  end
end
