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
  let(:contract) { described_class.new }
  let(:params) do
    {
      topics: { settings: { name: "settings-topic", config: { "cleanup.policy": "compact" } } },
      ui: { settings: { active: false } }
    }
  end

  it { assert(contract.call(params).success?) }

  context "when settings topic does not match the regexp" do
    before { params[:topics][:settings][:name] = "invalid topic!" }

    it { refute(contract.call(params).success?) }
  end

  context "when settings topic config is empty" do
    before { params[:topics][:settings][:config] = {} }

    it { refute(contract.call(params).success?) }
  end

  context "when settings topic config has non-symbol keys" do
    before { params[:topics][:settings][:config] = { "cleanup.policy" => "compact" } }

    it { refute(contract.call(params).success?) }
  end

  context "when settings active is not a boolean" do
    before { params[:ui][:settings][:active] = "true" }

    it { refute(contract.call(params).success?) }
  end
end
