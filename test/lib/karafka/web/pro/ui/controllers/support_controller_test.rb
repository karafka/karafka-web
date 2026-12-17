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

  describe "#show" do
    before { get "support" }

    it do
      assert_ok
      assert_body(breadcrumbs)
      refute_body("Karafka Pro")
    end
  end

  describe "navigation" do
    before { get "support" }

    it "expect to group the items into sections in order" do
      assert_ok

      labels = %w[
        Dashboard Applications Consumers Jobs Routing Health Kafka Cluster Topics Groups
        Messages Explorer Errors DLQ Recurring\ Tasks Scheduled\ Messages Status Support
      ]

      positions = labels.map do |label|
        body.index(">#{label}</span>") || body.index(">#{label}</li>")
      end

      assert_empty(labels.zip(positions).select { |_, position| position.nil? })
      assert_equal(positions.sort, positions)
    end

    it "expect to link Groups to the consumer groups" do
      assert_body('href="/consumer_groups"')
      refute_body(">Cron<")
      refute_body(">Schedules<")
    end
  end
end
