# frozen_string_literal: true

module Karafka
  module Web
    module Ui
      module Models
        class Status
          module Checks
            # Checks if all active topics in the routing exist in the cluster.
            #
            # This identifies topics that are configured in the routing but don't
            # actually exist in Kafka. Pattern-based topics are excluded from this
            # check since they may not exist yet. The Web UI's own consumer group is
            # excluded too, because the topics check covers those topics.
            #
            # @note This is a warning-only check - missing topics don't block
            #   the dependency chain but should be addressed.
            #
            # @note Depends only on the connection because it needs only the cluster metadata.
            #   A routed topic missing from Kafka is often why nothing reports, so this must
            #   still run when the consumers reporting chain halts.
            class RoutingTopicsPresence < Base
              depends_on :connection

              class << self
                # @return [Array] empty array for halted state
                def halted_details
                  []
                end
              end

              # Executes the routing topics presence check.
              #
              # Compares routed topics against existing cluster topics.
              #
              # @return [Status::Step] success if all exist, warning if any missing
              def call
                existing = context.cluster_info.topics.map { |topic| topic[:topic_name] }

                missing = ::Karafka::App
                  .routes
                  # The Web UI topics are ours, not the user's routing. Telling the user to
                  # create them by hand would hide the real fix: install or migrate.
                  .reject { |group| group.name == ::Karafka::Web.config.group_id }
                  .flat_map(&:topics)
                  .flat_map { |topics| topics.map(&:itself) }
                  .select(&:active?)
                  .reject { |topic| topic.respond_to?(:patterns?) ? topic.patterns? : nil }
                  .map(&:name)
                  .uniq
                  .then { |routed_topics| routed_topics - existing }

                step(missing.empty? ? :success : :warning, missing)
              end
            end
          end
        end
      end
    end
  end
end
