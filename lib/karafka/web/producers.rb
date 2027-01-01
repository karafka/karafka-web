# frozen_string_literal: true

module Karafka
  module Web
    # Facade over the producers the Web UI dispatches through
    module Producers
      # librdkafka setting names that select the acknowledgement level. Both names set the same
      # librdkafka field, so only the last one in a configuration hash applies.
      ACKS_KEYS = %i[acks request.required.acks].freeze

      private_constant :ACKS_KEYS

      class << self
        # @return [WaterDrop::Producer, nil] the configured Web UI producer (a fire-and-forget
        #   `acks: 0` reporting producer by default). Alias of {Karafka::Web.producer}.
        def default
          Web.producer
        end

        # @return [WaterDrop::Producer, WaterDrop::Producer::Variant] a variant that waits for at
        #   least one broker acknowledgement (`acks: 1`), so user-initiated produces are confirmed
        #   rather than fire-and-forget. The Web UI wrapper builds this variant itself. A custom
        #   producer is returned unchanged unless it is really `acks: 0`, because then it cannot
        #   keep this promise: it gets an `acks: 1` variant of itself, sharing its client.
        #   librdkafka keeps the first configuration a client applies to a topic, so the variant
        #   confirms topics this client has not already written to with `acks: 0`.
        def acked
          return default.acked if default.respond_to?(:acked)
          return default if default.idempotent? || default.transactional?
          return default unless fire_and_forget?(default)

          default.variant(topic_config: { acks: 1 })
        end

        private

        # Checks whether a producer writes fire-and-forget, so it cannot keep an acknowledgement
        # promise
        #
        # @param producer [WaterDrop::Producer, WaterDrop::Producer::Variant] producer to check
        # @return [Boolean] true when the acks in effect for its writes is `0`
        #
        # librdkafka reads `acks` and its alias `request.required.acks` as one field and applies
        # them in hash order, so the last matching entry decides. A variant with its own topic
        # config writes with librdkafka's topic defaults plus that config, so only its own acks
        # apply there; an empty topic config keeps the producer's settings.
        def fire_and_forget?(producer)
          config =
            if producer.respond_to?(:topic_config) && !producer.topic_config.empty?
              producer.topic_config
            else
              producer.config.kafka.to_h
            end

          acks = config.select { |key, _| ACKS_KEYS.include?(key) }.values.last

          acks.to_s == "0"
        end
      end
    end
  end
end
