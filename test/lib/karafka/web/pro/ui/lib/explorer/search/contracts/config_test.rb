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

  let(:matcher) { Karafka::Web::Pro::Ui::Lib::Explorer::Search::Matchers::RawHeaderIncludes }

  let(:params) do
    {
      ui: {
        search: {
          matchers: [matcher],
          limits: [100, 1000, 10_000],
          timeout: 100
        }
      }
    }
  end

  context "when all values are valid" do
    it "is valid" do
      assert(contract.call(params).success?)
    end
  end

  context "when matchers is not an array" do
    before { params[:ui][:search][:matchers] = "not_an_array" }

    it { refute(contract.call(params).success?) }
  end

  context "when matchers is an empty array" do
    before { params[:ui][:search][:matchers] = [] }

    it { refute(contract.call(params).success?) }
  end

  context "when a matcher does not respond to name" do
    let(:invalid_matcher) { Object.new }

    before { params[:ui][:search][:matchers] = [invalid_matcher] }

    it "is invalid because the matcher does not respond to #name" do
      result = contract.call(params)

      refute(result.success?)
      assert_equal(
        "must be a class that responds to #name and whose instances respond to #call",
        result.errors[:"ui.search.matchers"]
      )
    end
  end

  context "when a matcher class has callable instances but no public name" do
    let(:invalid_matcher) do
      Class.new do
        def call
          # some implementation
        end

        private_class_method :name
      end
    end

    before { params[:ui][:search][:matchers] = [invalid_matcher] }

    it "is invalid because the matcher does not respond to #name" do
      result = contract.call(params)

      refute(result.success?)
      assert_equal(
        "must be a class that responds to #name and whose instances respond to #call",
        result.errors[:"ui.search.matchers"]
      )
    end
  end

  context "when a matcher does not respond to call" do
    let(:invalid_matcher) { Class.new }

    before { params[:ui][:search][:matchers] = [invalid_matcher] }

    it "is invalid because the matcher instance is not callable" do
      result = contract.call(params)

      refute(result.success?)
      assert_equal(
        "must be a class that responds to #name and whose instances respond to #call",
        result.errors[:"ui.search.matchers"]
      )
    end
  end

  context "when a matcher is a Struct instance that responds to name" do
    let(:invalid_matcher) { Struct.new(:name).new("struct_matcher") }

    before { params[:ui][:search][:matchers] = [invalid_matcher] }

    it "is invalid because the matcher is not a class" do
      result = contract.call(params)

      refute(result.success?)
      assert_equal(
        "must be a class that responds to #name and whose instances respond to #call",
        result.errors[:"ui.search.matchers"]
      )
    end
  end

  context "when a matcher is a named module with callable instances" do
    let(:invalid_matcher) do
      Module.new do
        define_singleton_method(:name) { "module_matcher" }

        def call
          # some implementation
        end
      end
    end

    before { params[:ui][:search][:matchers] = [invalid_matcher] }

    it "is invalid because the matcher is not a class" do
      result = contract.call(params)

      refute(result.success?)
      assert_equal(
        "must be a class that responds to #name and whose instances respond to #call",
        result.errors[:"ui.search.matchers"]
      )
    end
  end

  context "when matchers have duplicate names" do
    let(:duplicate_matcher) do
      matcher_name = matcher.name

      Class.new do
        define_singleton_method(:name) { matcher_name }

        def call
          # some implementation
        end
      end
    end

    before { params[:ui][:search][:matchers] = [matcher, duplicate_matcher] }

    it "is invalid because the matcher names are not unique" do
      result = contract.call(params)

      refute(result.success?)
      assert_equal(
        "all matchers names must be unique",
        result.errors[:"ui.search.matchers"]
      )
    end
  end

  context "when a matcher name is not a string" do
    let(:invalid_matcher) do
      Class.new do
        def call
          raise
        end
      end
    end

    before { params[:ui][:search][:matchers] = [invalid_matcher] }

    it "is invalid because the matcher name must be a non-empty string" do
      result = contract.call(params)

      refute(result.success?)
      assert_equal(
        "all matchers names must be non-empty strings",
        result.errors[:"ui.search.matchers"]
      )
    end
  end

  context "when a matcher name is an empty string" do
    let(:invalid_matcher) do
      Class.new do
        define_singleton_method(:name) { "" }

        def call
          # some implementation
        end
      end
    end

    before { params[:ui][:search][:matchers] = [invalid_matcher] }

    it "is invalid because the matcher name must be a non-empty string" do
      result = contract.call(params)

      refute(result.success?)
      assert_equal(
        "all matchers names must be non-empty strings",
        result.errors[:"ui.search.matchers"]
      )
    end
  end

  context "when a matcher name is a symbol" do
    let(:invalid_matcher) do
      Class.new do
        define_singleton_method(:name) { :symbol_name }

        def call
          # some implementation
        end
      end
    end

    before { params[:ui][:search][:matchers] = [invalid_matcher] }

    it "is invalid because the matcher name must be a non-empty string" do
      result = contract.call(params)

      refute(result.success?)
      assert_equal(
        "all matchers names must be non-empty strings",
        result.errors[:"ui.search.matchers"]
      )
    end
  end

  context "when a matcher name is an integer" do
    let(:invalid_matcher) do
      Class.new do
        define_singleton_method(:name) { 42 }

        def call
          # some implementation
        end
      end
    end

    before { params[:ui][:search][:matchers] = [invalid_matcher] }

    it "is invalid because the matcher name must be a non-empty string" do
      result = contract.call(params)

      refute(result.success?)
      assert_equal(
        "all matchers names must be non-empty strings",
        result.errors[:"ui.search.matchers"]
      )
    end
  end

  context "when limits is not an array" do
    before { params[:ui][:search][:limits] = "not_an_array" }

    it { refute(contract.call(params).success?) }
  end

  context "when limits is an empty array" do
    before { params[:ui][:search][:limits] = [] }

    it { refute(contract.call(params).success?) }
  end

  context "when limits contains negative numbers" do
    before { params[:ui][:search][:limits] = [-100] }

    it { refute(contract.call(params).success?) }
  end

  context "when limits contains non-numbers" do
    before { params[:ui][:search][:limits] = ["na"] }

    it { refute(contract.call(params).success?) }
  end

  context "when timeout is not an integer" do
    before { params[:ui][:search][:timeout] = [] }

    it { refute(contract.call(params).success?) }
  end

  context "when timeout is not positive" do
    before { params[:ui][:search][:timeout] = 0 }

    it { refute(contract.call(params).success?) }
  end
end
