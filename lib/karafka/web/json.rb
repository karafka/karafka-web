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
        # @return [Hash] hash with process, details and jobs tags as arrays, or the same hash
        #   when none of them holds tags
        def untag_tracking(hash)
          process = hash[:process]
          details = hash[:details]
          jobs = hash[:jobs]

          return hash if process.nil? && details.nil? && jobs.nil?

          process_tagged = tagged?(process)
          details_tagged = tagged?(details)
          jobs_tagged = jobs.is_a?(Array) && jobs.any? { |job| tagged?(job) }

          return hash unless process_tagged || details_tagged || jobs_tagged

          untagged = {}
          untagged[:process] = untag(process) if process_tagged
          untagged[:details] = untag(details) if details_tagged
          untagged[:jobs] = jobs.map { |job| tagged?(job) ? untag(job) : job } if jobs_tagged

          hash.merge(untagged)
        end

        # @param value [Object] value that may be a hash with tags under the `:tags` key
        # @return [Boolean] does the value hold tags
        def tagged?(value)
          value.is_a?(Hash) && value[:tags].is_a?(::Karafka::Core::Taggable::Tags)
        end

        # @param hash [Hash] hash with tags under the `:tags` key
        # @return [Hash] hash with tags as an array
        def untag(hash)
          hash.merge(tags: hash[:tags].to_a)
        end
      end
    end
  end
end
