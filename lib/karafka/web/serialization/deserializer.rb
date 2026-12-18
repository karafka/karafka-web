# frozen_string_literal: true

module Karafka
  module Web
    # Namespace for the wire format of the Web topics
    module Serialization
      # Web reporting deserializer
      #
      # @note We use `symbolize_names` because we want to use the same convention of hash building
      #   for producing, consuming and displaying metrics related data
      #
      # @note We have to check if we compress the data, because older Web-UI versions were not
      #   compressing the payload.
      class Deserializer
        # Errors `#call` raises for a payload it cannot deserialize: invalid JSON or a corrupt
        # zlib body. Callers displaying foreign records rescue these and render a placeholder
        ERRORS = [Web::Json::ParserError, Zlib::Error].freeze

        # @param message [::Karafka::Messages::Message]
        # @return [Object, nil] deserialized data or `nil` for a tombstone / null-value record
        #
        # @note A `nil` raw payload (a tombstone or any null-value record, for example a foreign
        #   message published to one of our topics) has nothing to deserialize. We return `nil`
        #   rather than letting `JSON.parse(nil)` / `Zlib::Inflate.inflate(nil)` raise a
        #   `TypeError`, which would 500 the views reading such a record (e.g. the Errors views).
        def call(message)
          return nil if message.raw_payload.nil?

          raw_payload = decompress(message.raw_payload, message.headers)

          Web::Json.parse(
            raw_payload,
            symbolize_names: true,
            # We allow duplicates keys because of a fixed bug that was causing duplicated process
            # ids to leak into the consumers states data. Once a proper migration is written, this
            # can be retired
            # See https://github.com/karafka/karafka-web/issues/741
            allow_duplicate_key: true
          )
        end

        # @param raw_payload [String] raw message payload
        # @param headers [Hash] message headers
        # @return [String] payload decompressed when the zlib header is present, otherwise as-is
        #
        # @note Does not rescue decompression failures. Callers decide how to handle them.
        def decompress(raw_payload, headers)
          return raw_payload unless headers.key?("zlib")

          Zlib::Inflate.inflate(raw_payload)
        end
      end
    end
  end
end
