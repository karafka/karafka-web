# frozen_string_literal: true

module Karafka
  module Web
    module Tracking
      module Helpers
        # Turns tags of the consumers reports and errors into arrays before they are serialized
        #
        # @note `Karafka::Core::Taggable::Tags#to_json` calls `Array#to_json`, which ActiveSupport
        #   overrides, and on some Rails versions it fails with json 3. Only the keys that hold
        #   tags are checked, not the whole payload.
        module Untagging
          # @param payload [Hash] consumers report or error
          # @return [Hash] payload with process, details and jobs tags as arrays, or the same
          #   payload when none of them holds tags
          def untag(payload)
            process = payload[:process]
            details = payload[:details]
            jobs = payload[:jobs]

            process_tagged = tagged?(process)
            details_tagged = tagged?(details)
            jobs_tagged = jobs.is_a?(Array) && jobs.any? { |job| tagged?(job) }

            return payload unless process_tagged || details_tagged || jobs_tagged

            untagged = {}
            untagged[:process] = tags_to_array(process) if process_tagged
            untagged[:details] = tags_to_array(details) if details_tagged
            untagged[:jobs] = jobs.map { |job| tagged?(job) ? tags_to_array(job) : job } if jobs_tagged

            payload.merge(untagged)
          end

          private

          # @param value [Object] value that may be a hash with tags under the `:tags` key
          # @return [Boolean] does the value hold tags
          def tagged?(value)
            value.is_a?(Hash) && value[:tags].is_a?(::Karafka::Core::Taggable::Tags)
          end

          # @param hash [Hash] hash with tags under the `:tags` key
          # @return [Hash] hash with tags as an array
          def tags_to_array(hash)
            hash.merge(tags: hash[:tags].to_a)
          end
        end
      end
    end
  end
end
