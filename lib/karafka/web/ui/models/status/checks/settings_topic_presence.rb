# frozen_string_literal: true

module Karafka
  module Web
    module Ui
      module Models
        class Status
          module Checks
            # Checks if the settings topic exists when the Pro runtime settings are turned on.
            #
            # Without the topic the settings cannot be read, so a process that has read no
            # valid settings keeps the MCP changing and messages tools off and uses the boot
            # configuration for the rest. For OSS users and when the runtime settings are off,
            # this check always succeeds.
            class SettingsTopicPresence < Base
              depends_on :topics

              # Executes the settings topic presence check.
              #
              # @return [Status::Step] success if not used or if topic exists, warning if used and
              #   the topic is missing
              def call
                return step(:success) unless ::Karafka.pro?
                return step(:success) unless ::Karafka::Web.config.ui.settings.active

                topic_name = ::Karafka::Web.config.topics.settings.name
                present = context.cluster_info.topics.any? do |topic|
                  topic[:topic_name] == topic_name
                end

                step(present ? :success : :warning, { topic_name: topic_name, present: present })
              end
            end
          end
        end
      end
    end
  end
end
