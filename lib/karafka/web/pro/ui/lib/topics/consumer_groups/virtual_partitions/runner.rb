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

module Karafka
  module Web
    module Pro
      module Ui
        module Lib
          module Topics
            module ConsumerGroups
              module VirtualPartitions
                # Samples the most recent messages of given partitions and runs the Karafka Pro
                # Virtual Partitions estimator on them within the configured time limit
                #
                # @note `Estimator#call` is not used because its read loop cannot be stopped.
                #   Interrupting it with `Timeout` can lose a message that librdkafka already
                #   handed over, and closing the consumer then never returns.
                class Runner
                  include Karafka::Core::Helpers::Time

                  # The message data the estimator needs. Payloads are not kept, so the memory usage
                  # does not depend on their size.
                  #
                  # It is not a Struct because the estimator uses messages as hash keys and hashing
                  # by value is slower.
                  class SampledMessage
                    attr_reader :topic, :partition, :offset, :raw_key

                    # @param message [Karafka::Messages::Message]
                    def initialize(message)
                      @topic = message.topic
                      @partition = message.partition
                      @offset = message.offset
                      @raw_key = message.raw_key
                    end
                  end

                  # By default librdkafka prefetches up to 64 MB per partition, so a page of
                  # partitions could take over 1 GB. With a small prefetch queue the default backoff
                  # of 1 second would slow the read down.
                  ITERATOR_SETTINGS = {
                    "auto.offset.reset": "beginning",
                    "queued.max.messages.kbytes": 1_024,
                    "fetch.queue.backoff.ms": 10
                  }.freeze

                  # Min number of messages to analyze at once. Each analysis has a fixed cost, so
                  # analyzing small batches one by one is slow.
                  MIN_ANALYZED_MESSAGES = 1_000

                  private_constant :SampledMessage, :ITERATOR_SETTINGS, :MIN_ANALYZED_MESSAGES

                  # @param topic_name [String] topic to estimate
                  # @param partitions [Array<Integer>] partitions to sample
                  # @param form [Hash] normalized and valid estimation form data
                  def initialize(topic_name, partitions, form)
                    @topic_name = topic_name
                    @partitions = partitions
                    @sample_size = form.fetch(:sample_size).to_i

                    batch_size = form.fetch(:batch_size).to_i
                    # Only whole batches can be analyzed separately without changing the result
                    @buffer_size = batch_size * MIN_ANALYZED_MESSAGES.fdiv(batch_size).ceil

                    settings = {
                      concurrency: form.fetch(:concurrency).to_i,
                      distribution: form.fetch(:distribution).to_sym,
                      batch_size: batch_size,
                      sample_size: @sample_size
                    }

                    estimator = ::Karafka::Pro::Processing::ConsumerGroups::VirtualPartitions::Estimator

                    @estimator = estimator.new(
                      **settings,
                      partitioner: method(:partition_key),
                      details: true
                    )
                    @result_builder = estimator::ResultBuilder.new(settings: settings, details: false)
                  end

                  # @return [Hash, nil] estimator result with all the requested partitions or nil
                  #   when the time limit was reached
                  def call
                    @deadline = monotonic_now + Web.config.ui.topics.consumer_groups.virtual_partitions.timeout

                    catch(:timeout) do
                      @result_builder.call(@topic_name, batches_stats)
                    end
                  end

                  private

                  # Analyzes the most recent messages while reading them, so only the stats of the
                  # batches are kept and not the whole sample
                  #
                  # @return [Hash{Integer => Array<Hash>}] batches stats per partition
                  def batches_stats
                    buffers = @partitions.to_h { |partition| [partition, []] }
                    stats = @partitions.to_h { |partition| [partition, []] }

                    # Without `yield_nil` the time limit would not be checked when Kafka stalls
                    iterator = Karafka::Pro::Iterator.new(
                      { @topic_name => @partitions.to_h { |partition| [partition, -@sample_size] } },
                      settings: ITERATOR_SETTINGS,
                      yield_nil: true
                    )

                    iterator.each do |message|
                      check_time_limit

                      next unless message

                      partition = message.partition
                      buffer = buffers[partition]
                      buffer << SampledMessage.new(message)

                      next if buffer.size < @buffer_size

                      stats[partition].concat(analyze(partition, buffer))
                      buffer.clear
                    end

                    buffers.each do |partition, buffer|
                      stats[partition].concat(analyze(partition, buffer)) unless buffer.empty?
                    end

                    stats
                  end

                  # @param partition [Integer]
                  # @param messages [Array<SampledMessage>] messages of the partition
                  # @return [Array<Hash>] stats of each batch
                  def analyze(partition, messages)
                    @estimator.analyze(messages).dig(:partitions, partition, :batches_details)
                  end

                  # @param message [SampledMessage]
                  # @return [String, nil] key by which messages are grouped
                  def partition_key(message)
                    check_time_limit

                    message.raw_key
                  end

                  # Stops the run when the time limit was reached. It uses `throw` because the
                  # estimator rescues errors raised by the partitioner.
                  def check_time_limit
                    throw(:timeout) if monotonic_now > @deadline
                  end
                end
              end
            end
          end
        end
      end
    end
  end
end
