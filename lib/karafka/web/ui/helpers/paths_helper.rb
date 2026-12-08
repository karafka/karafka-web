# frozen_string_literal: true

module Karafka
  module Web
    module Ui
      module Helpers
        # Helper for web ui paths builders
        module PathsHelper
          # Characters a path segment may hold as they are: RFC 3986 `pchar` without `%` and `&`.
          # Some views put paths in `href` without HTML escaping, where `&amp;` would become `&`.
          PLAIN_PATH_CHARACTERS = %q{A-Za-z0-9\-._~!$'()*+,;=:@}

          # Path segment made only of plain characters
          PLAIN_PATH_SEGMENT = /\A[#{PLAIN_PATH_CHARACTERS}]*\z/

          # Path made only of plain characters and `/`
          PLAIN_PATH = %r{\A[#{PLAIN_PATH_CHARACTERS}/]*\z}

          # Byte that has to be percent-encoded in a path segment
          UNSAFE_PATH_BYTE = /[^#{PLAIN_PATH_CHARACTERS}]/n

          private_constant :PLAIN_PATH_CHARACTERS, :PLAIN_PATH_SEGMENT, :PLAIN_PATH, :UNSAFE_PATH_BYTE

          # Method that can be used to have conditions in breadcrumbs, etc based on the action
          # we're in
          #
          # @param args [Array<Symbol>] action names we want to check
          # @return [Boolean] true if any matches the current action name
          def action?(*args)
            args.include?(@current_action_name)
          end

          # Helper method to flatten nested hashes and arrays
          # @param prefix [String] The prefix for nested keys, initially an empty string.
          # @param hash [Hash, Array] The nested hash or array to be flattened.
          # @param result [Hash] The hash to store the flattened key-value pairs.
          # @return [Hash] The flattened hash with keys in bracket notation suitable for URL
          #   encoding.
          def flatten_params(prefix, hash, result = {})
            if hash.is_a?(Hash)
              hash.each do |k, v|
                new_prefix = prefix.empty? ? k.to_s : "#{prefix}[#{k}]"
                flatten_params(new_prefix, v, result)
              end
            elsif hash.is_a?(Array)
              hash.each_with_index do |v, i|
                new_prefix = "#{prefix}[#{i}]"
                flatten_params(new_prefix, v, result)
              end
            else
              result[prefix] = hash.to_s
            end

            result
          end

          # Generates a full path with the root path out of the provided arguments
          #
          # @param args [Array<String, Numeric>] arguments that will make the path
          # @return [String] path from the root
          #
          # @note This needs to be done that way with the `#root_path` because the web UI can be
          #   mounted in a sub-path and we need to make sure our all paths are relative to "our"
          #   root, not the root of the app in which it was mounted.
          def root_path(*args)
            "#{env.fetch("SCRIPT_NAME")}/#{args.join("/")}"
          end

          # Generates a full path to any asset with our web-ui version. We ship all assets with
          # the version in the url to prevent those assets from being used after update. After
          # each web-ui update, assets are going to be re-fetched as the url will change
          #
          # @param local_path [String] local path to the asset
          # @return [String] full path to the asst including correct root path
          def asset_path(local_path)
            root_path("assets/#{Karafka::Web::VERSION}/#{local_path}")
          end

          # @param value [String, Integer, Symbol] value to put in a path, like a consumer group id.
          #   Kafka group ids may hold any character, so the value is encoded as a single path
          #   segment.
          # @return [String, Integer, Symbol] value with unsafe characters percent-encoded
          def encode_path_segment(value)
            return value unless value.is_a?(String)
            return value if PLAIN_PATH_SEGMENT.match?(value)

            value.b.gsub(UNSAFE_PATH_BYTE) { |byte| format("%%%02X", byte.ord) }
          end

          # @param segments [Array<String, Integer, Symbol>] path segments
          # @return [String] segments joined with `/`, each encoded as one path segment
          # @note A plain path is checked once as a whole. A `/` inside a segment makes the
          #   separator count differ, so such paths encode segment by segment.
          def encode_path_segments(segments)
            path = segments.join("/")

            return path if PLAIN_PATH.match?(path) && path.count("/") == segments.size - 1

            segments.map { |segment| encode_path_segment(segment) }.join("/")
          end

          # Helps build consumers paths
          #
          # @param segments [Array<String, Integer>] path segments, each encoded as one segment
          # @return [String] consumers scope path
          def consumers_path(*segments)
            return root_path("consumers") if segments.empty?

            "#{env.fetch("SCRIPT_NAME")}/consumers/#{encode_path_segments(segments)}"
          end
        end
      end
    end
  end
end
