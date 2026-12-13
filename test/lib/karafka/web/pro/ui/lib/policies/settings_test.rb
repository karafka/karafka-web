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
  let(:policy) { described_class.new }
  let(:current) { { mcp: { changing_tools: %w[a b], messages: { active: current_messages } } } }
  let(:current_messages) { true }

  def requested(tools, messages)
    { mcp: { changing_tools: tools, messages: { active: messages } } }
  end

  describe "#change?" do
    context "when the change keeps the settings" do
      it { assert(policy.change?({}, current, requested(%w[a b], true))) }
    end

    context "when the change narrows the tools and turns the messages tools off" do
      it { assert(policy.change?({}, current, requested(%w[a], false))) }
    end

    context "when the change enables a tool not enabled now" do
      it { refute(policy.change?({}, current, requested(%w[a b c], true))) }
    end

    context "when the change turns the messages tools on" do
      let(:current_messages) { false }

      it { refute(policy.change?({}, current, requested(%w[a b], true))) }
    end
  end
end
