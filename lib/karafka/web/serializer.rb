# frozen_string_literal: true

module Karafka
  module Web
    # Web reporting serializer. The pair of the `Deserializer`.
    #
    # @note This is the single place that defines the wire format of the Web topics: JSON
    #   compressed with `Zlib::Deflate` plus a `"zlib" => "true"` header telling the readers to
    #   decompress. Keep it paired with `Deserializer#decompress`.
    class Serializer
      # @param data [Hash] data we want to dispatch to one of the Web topics
      # @return [Hash] `:payload` with the compressed JSON and `:headers` with the compression
      #   marker, ready to be merged into a producer message hash
      def call(data)
        {
          payload: Zlib::Deflate.deflate(Web::Json.generate(data)),
          headers: { "zlib" => "true" }
        }
      end
    end
  end
end
