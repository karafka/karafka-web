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
  let(:matcher_class) { described_class }

  describe ".active?" do
    it { assert(matcher_class.active?(rand.to_s)) }
  end

  describe ".name" do
    it "returns the name of the matcher based on the class name" do
      assert_equal("Base", matcher_class.name)
    end

    context "when the class name has multiple words" do
      let(:matcher_class) do
        Class.new(Karafka::Web::Pro::Ui::Lib::Explorer::Search::Matchers::Base) do
          class << self
            def to_s
              "Karafka::Web::Pro::Ui::Lib::Explorer::Search::Matchers::CustomMatcher"
            end
          end
        end
      end

      it "returns the name with spaces between words" do
        assert_equal("Custom matcher", matcher_class.name)
      end
    end
  end

  describe "#call" do
    let(:matcher_instance) { matcher_class.new }
    let(:phrase) { "test phrase" }
    let(:msg) { stub }

    it "raises NotImplementedError" do
      e = assert_raises(NotImplementedError) { matcher_instance.call(phrase, msg) }
      assert_includes(e.message, "Implement in a subclass")
    end
  end
end
