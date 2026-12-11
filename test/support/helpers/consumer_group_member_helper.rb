# frozen_string_literal: true

# Helpers for specs that need a consumer group with a live member
module ConsumerGroupMemberHelper
  # Subscribes the consumer and polls until it gets an assignment, so its consumer group has a
  # member when this returns
  #
  # @param consumer [Rdkafka::Consumer] consumer of the consumer group that should get a member
  # @param topic [String] topic to subscribe to
  def join_consumer_group(consumer, topic)
    consumer.subscribe(topic)

    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 30

    while consumer.assignment.empty?
      raise "no assignment" if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline

      consumer.poll(100)
    end
  end
end
