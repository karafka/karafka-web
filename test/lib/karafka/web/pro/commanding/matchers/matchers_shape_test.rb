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
  let(:matcher) { described_class.new(msg) }

  let(:msg) { stub(payload: { matchers: matchers_value }) }

  describe "#matches?" do
    context "when matchers is a hash" do
      let(:matchers_value) { { process_id: "1234" } }

      it { assert(matcher.matches?) }
    end

    context "when matchers is an empty hash" do
      let(:matchers_value) { {} }

      it { assert(matcher.matches?) }
    end

    context "when the message has no matchers" do
      let(:msg) { stub(payload: { type: "request" }) }

      it { assert(matcher.matches?) }
    end

    context "when matchers is explicitly nil" do
      let(:matchers_value) { nil }

      it { assert(matcher.matches?) }
    end

    context "when matchers is an empty array" do
      let(:matchers_value) { [] }

      it { refute(matcher.matches?) }
    end

    context "when matchers is a non-empty array" do
      let(:matchers_value) { ["process_id"] }

      it { refute(matcher.matches?) }
    end

    context "when matchers is a string" do
      let(:matchers_value) { "process_id" }

      it { refute(matcher.matches?) }
    end

    context "when matchers is a number" do
      let(:matchers_value) { 1 }

      it { refute(matcher.matches?) }
    end

    context "when matchers is false" do
      let(:matchers_value) { false }

      it { refute(matcher.matches?) }
    end
  end
end
