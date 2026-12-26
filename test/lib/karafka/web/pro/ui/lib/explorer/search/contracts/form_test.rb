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
      phrase: "search phrase",
      limit: 10_000,
      matcher: "Raw header includes",
      offset_type: "latest",
      offset: 0,
      timestamp: ((Time.now.to_f + 30) * 1_000).to_i,
      partitions: %w[partition1 partition2]
    }
  end

  context "when all values are valid" do
    it "is valid" do
      assert(contract.call(params).success?)
    end
  end

  context "when phrase is invalid" do
    context "when phrase is not a string" do
      before { params[:phrase] = 123 }

      it { refute(contract.call(params).success?) }
    end

    context "when phrase is empty" do
      before { params[:phrase] = "" }

      it { refute(contract.call(params).success?) }
    end
  end

  context "when limit is invalid" do
    context "when limit is not an integer" do
      before { params[:limit] = "not_an_integer" }

      it { refute(contract.call(params).success?) }
    end

    context "when limit is less than 1" do
      before { params[:limit] = 0 }

      it { refute(contract.call(params).success?) }
    end

    context "when limit is greater than 100_000" do
      before { params[:limit] = 100_001 }

      it { refute(contract.call(params).success?) }
    end
  end

  context "when matcher is invalid" do
    context "when matcher is not in the declared matchers" do
      before { params[:matcher] = "InvalidMatcher" }

      it { refute(contract.call(params).success?) }
    end
  end

  context "when offset_type is invalid" do
    context "when offset_type is not a valid option" do
      before { params[:offset_type] = "invalid_type" }

      it { refute(contract.call(params).success?) }
    end
  end

  context "when offset is invalid" do
    context "when offset is not an integer" do
      before { params[:offset] = "not_an_integer" }

      it { refute(contract.call(params).success?) }
    end

    context "when offset is negative" do
      before { params[:offset] = -1 }

      it { refute(contract.call(params).success?) }
    end
  end

  context "when timestamp is invalid" do
    context "when timestamp is not an integer" do
      before { params[:timestamp] = "not_an_integer" }

      it { refute(contract.call(params).success?) }
    end

    context "when timestamp is negative" do
      before { params[:timestamp] = -1 }

      it { refute(contract.call(params).success?) }
    end

    context "when timestamp is in the future" do
      before { params[:timestamp] = ((Time.now.to_f + 120) * 1_000).to_i }

      it { refute(contract.call(params).success?) }
    end
  end

  context "when partitions is invalid" do
    context "when partitions is not an array" do
      before { params[:partitions] = "not_an_array" }

      it { refute(contract.call(params).success?) }
    end

    context "when partitions is an empty array" do
      before { params[:partitions] = [] }

      it { refute(contract.call(params).success?) }
    end

    context "when partitions contains non-string elements" do
      before { params[:partitions] = [1, 2, 3] }

      it { refute(contract.call(params).success?) }
    end

    context "when partitions contains invalid UTF-8 bytes" do
      before { params[:partitions] = ["partition1", (+"part\xFFion").force_encoding("UTF-8")] }

      it "accepts them because the rule only checks the type" do
        assert(contract.call(params).success?)
      end
    end
  end
end
