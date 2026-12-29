# frozen_string_literal: true

module Karafka
  module Web
    # Namespace for reading and publishing the aggregated consumers states and metrics data
    module States
      # Object responsible for publishing states data back into Kafka so it can be used in the UI
      class Publisher
        class << self
          # Publishes data back to Kafka in an async fashion
          #
          # @param consumers_state [Hash] consumers current state
          # @param consumers_metrics [Hash] consumers current metrics
          def publish(consumers_state, consumers_metrics)
            ::Karafka::Web.producer.produce_many_async(
              prepare_data(consumers_state, consumers_metrics)
            )
          end

          # Publishes data back to Kafka and waits for every in-sync replica to acknowledge it
          #
          # This runs on the migration path, where a write the broker rejects must stop the
          # migration instead of being dropped silently, so we use the fully acknowledged producer
          # and not the fire-and-forget reporting one.
          #
          # @param consumers_state [Hash] consumers current state
          # @param consumers_metrics [Hash] consumers current metrics
          def publish!(consumers_state, consumers_metrics)
            ::Karafka::Web.producers.fully_acked.produce_many_sync(
              prepare_data(consumers_state, consumers_metrics)
            )
          end

          private

          # Converts the states into format that we can dispatch to Kafka
          #
          # @param consumers_state [Hash] consumers current state
          # @param consumers_metrics [Hash] consumers current metrics
          # @return [Array<Hash>]
          def prepare_data(consumers_state, consumers_metrics)
            serializer = Web::Serialization::Serializer.new

            [
              {
                topic: Karafka::Web.config.topics.consumers.states.name,
                # This will ensure that the consumer states are compacted
                key: Karafka::Web.config.topics.consumers.states.name,
                partition: 0
              }.merge(serializer.call(consumers_state)),
              {
                topic: Karafka::Web.config.topics.consumers.metrics.name,
                key: Karafka::Web.config.topics.consumers.metrics.name,
                partition: 0
              }.merge(serializer.call(consumers_metrics))
            ]
          end
        end
      end
    end
  end
end
