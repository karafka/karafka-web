# frozen_string_literal: true

module Karafka
  module Web
    # JSON proxy used by the whole Web UI, so no code references `::JSON` directly
    #
    # @note We never use `#to_json`. ActiveSupport overrides it, and on some Rails versions it
    #   fails with json 3
    module Json
      # Raised when the source is not valid JSON
      ParserError = ::JSON::ParserError

      class << self
        # @param object [Object] object to serialize
        # @return [String] JSON
        #
        # @note `Karafka::Core::Taggable::Tags#to_json` calls `Array#to_json`, which ActiveSupport
        #   overrides, so tags of the tracking reports and errors are generated as arrays. Only
        #   the keys that hold them are checked, not the whole payload.
        def generate(object)
          ::JSON.generate(object.is_a?(Hash) ? untag_tracking(object) : object)
        end

        # @param object [Object] object to serialize
        # @return [String] human readable JSON
        def pretty_generate(object)
          ::JSON.pretty_generate(object)
        end

        # Takes the same arguments as `::JSON.parse`. They are forwarded with `...` because
        # collecting them as `**options` allocates a Hash per call (once per parsed message)
        #
        # @return [Object] parsed data
        def parse(...)
          ::JSON.parse(...)
        end

        private

        # @param hash [Hash] tracking report, error or any other hash
        # @return [Hash] hash with process, details and jobs tags as arrays
        def untag_tracking(hash)
          process = hash[:process]
          details = hash[:details]
          jobs = hash[:jobs]

          return hash unless process.is_a?(Hash) || details.is_a?(Hash) || jobs.is_a?(Array)

          untagged = {}
          untagged[:process] = untag(process) if process.is_a?(Hash)
          untagged[:details] = untag(details) if details.is_a?(Hash)
          untagged[:jobs] = jobs.map { |job| job.is_a?(Hash) ? untag(job) : job } if jobs.is_a?(Array)

          hash.merge(untagged)
        end

        # @param hash [Hash] hash that may hold tags under the `:tags` key
        # @return [Hash] hash with tags as an array
        def untag(hash)
          tags = hash[:tags]

          tags.is_a?(::Karafka::Core::Taggable::Tags) ? hash.merge(tags: tags.to_a) : hash
        end
      end
    end
  end
end
