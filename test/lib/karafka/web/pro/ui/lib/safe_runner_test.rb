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
  let(:safe_runner) { described_class.new(&block) }

  describe "#call" do
    context "when the block is successful" do
      let(:block) { -> { "success" } }

      it "returns the result of the block" do
        assert_equal("success", safe_runner.call)
      end

      it "sets success to true" do
        safe_runner.call

        assert(safe_runner.success?)
      end

      it "counts the allocations" do
        skip unless ObjectSpace.respond_to?(:trace_object_allocations_start)

        safe_runner.call

        assert_kind_of(Integer, safe_runner.allocations)
      end
    end

    context "when the block raises an error" do
      let(:block) { -> { raise StandardError, "failure" } }

      it "rescues the error and does not raise it" do
        safe_runner.call
      end

      it "stores the error" do
        safe_runner.call

        assert_kind_of(StandardError, safe_runner.error)
        assert_equal("failure", safe_runner.error.message)
      end

      it "sets success to false" do
        safe_runner.call

        refute(safe_runner.success?)
      end
    end

    context "when in the heapless mode" do
      let(:safe_runner) { described_class.new(heapless: true, &block) }

      context "when the block is successful" do
        let(:block) { -> { "success" } }

        it "returns the result of the block" do
          assert_equal("success", safe_runner.call)
        end

        it "sets success to true" do
          safe_runner.call

          assert(safe_runner.success?)
        end

        it "does not count the allocations" do
          safe_runner.call

          refute(safe_runner.allocations)
        end

        it "does not walk the heap, trace allocations or stop the GC" do
          ObjectSpace.expects(:each_object).never
          ObjectSpace.expects(:trace_object_allocations_start).never
          ObjectSpace.expects(:trace_object_allocations_stop).never
          GC.expects(:disable).never
          GC.expects(:enable).never

          safe_runner.call
        end

        it "still measures the cpu and total time" do
          times = Struct.new(:utime, :stime)
          safe_runner.stubs(:monotonic_now).returns(1.0, 3.0)
          ::Process.stubs(:times).returns(times.new(1.0, 0.5), times.new(2.0, 1.0))

          safe_runner.call

          assert_in_delta(1_500.0, safe_runner.cpu_time)
          assert_in_delta(2.0, safe_runner.total_time)
        end
      end

      context "when the block raises an error" do
        let(:block) { -> { raise StandardError, "failure" } }

        it "rescues the error and does not raise it" do
          safe_runner.call
        end

        it "stores the error" do
          safe_runner.call

          assert_kind_of(StandardError, safe_runner.error)
          assert_equal("failure", safe_runner.error.message)
        end

        it "sets success to false" do
          safe_runner.call

          refute(safe_runner.success?)
        end

        it "does not count the allocations" do
          safe_runner.call

          refute(safe_runner.allocations)
        end
      end
    end
  end

  describe "#executed?" do
    context "when before #call is invoked" do
      let(:block) { -> { "not called" } }

      it "returns false" do
        refute(safe_runner.executed?)
      end
    end

    context "when after #call is invoked" do
      let(:block) { -> { "called" } }

      it "returns true" do
        safe_runner.call

        assert(safe_runner.executed?)
      end
    end
  end

  describe "#success?" do
    context "when the block has not been executed yet" do
      let(:block) { -> { "deferred success" } }

      it "executes the block and returns true" do
        assert(safe_runner.success?)
      end
    end
  end

  describe "#failure?" do
    context "when the block raises an error" do
      let(:block) { -> { raise StandardError } }

      it "executes the block and returns true for failure" do
        assert(safe_runner.failure?)
      end
    end
  end
end
