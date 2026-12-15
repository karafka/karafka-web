# frozen_string_literal: true

module Karafka
  module Web
    module Management
      module Actions
        # Removes the Web-UI topics from Kafka
        class DeleteTopics < Base
          # Removes the Web-UI topics
          #
          # @param persistent [Boolean] should the Pro topics that outlive a state reset (trails and
          #   settings) be removed as well. Reset keeps them, so the incident trail and the runtime
          #   settings survive it
          def call(persistent: true)
            topics = [
              ::Karafka::Web.config.topics.consumers.states.name,
              ::Karafka::Web.config.topics.consumers.reports.name,
              ::Karafka::Web.config.topics.consumers.metrics.name,
              ::Karafka::Web.config.topics.consumers.commands.name,
              ::Karafka::Web.config.topics.errors.name
            ]

            if persistent && ::Karafka.pro?
              topics << ::Karafka::Web.config.topics.trails.name
              topics << ::Karafka::Web.config.topics.settings.name
            end

            topics.each do |topic_name|
              if existing_topics_names.include?(topic_name.to_s)
                puts "Removing #{topic_name}..."
                ::Karafka::Admin.delete_topic(topic_name)
                puts "Topic #{topic_name} #{successfully} deleted."
              else
                puts "Topic #{topic_name} not found."
              end
            end
          end
        end
      end
    end
  end
end
