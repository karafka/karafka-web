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
  let(:form) do
    {
      version: "0",
      changing_tools: { "karafka_pause_topic" => true },
      messages_active: false
    }
  end

  it { assert(contract.call(form).success?) }

  context "when messages_active is not given" do
    before { form[:messages_active] = nil }

    it { assert(contract.call(form).success?) }
  end

  %w[1abc -1 1.5].push("").each do |version|
    context "when version is #{version.inspect}" do
      before { form[:version] = version }

      it do
        assert_equal(
          "must be an integer that is 0 or greater",
          contract.call(form).errors[:version]
        )
      end
    end
  end

  context "when a tool is not a changing tool" do
    before { form[:changing_tools] = { "karafka_status" => true } }

    it do
      assert_equal(
        "must be changing tool names, each on or off",
        contract.call(form).errors[:changing_tools]
      )
    end
  end

  context "when the tools are not a hash" do
    before { form[:changing_tools] = %w[karafka_pause_topic] }

    it { assert(contract.call(form).errors.key?(:changing_tools)) }
  end

  context "when a tool is neither on nor off" do
    before { form[:changing_tools] = { "karafka_pause_topic" => "on" } }

    it { assert(contract.call(form).errors.key?(:changing_tools)) }
  end

  context "when messages_active is not a boolean" do
    before { form[:messages_active] = "true" }

    it do
      assert_equal(
        "must be empty, true or false",
        contract.call(form).errors[:messages_active]
      )
    end
  end
end
