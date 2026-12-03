# frozen_string_literal: true

# Karafka Pro - Source Available Commercial Software
# Copyright (c) 2017-present Maciej Mensfeld. All rights reserved.
#
# This software is NOT open source. It is source-available commercial software
# requiring a paid license for use. It is NOT covered by LGPL.
#
# The author retains all right, title, and interest in this software,
# including all copyrights, patents, and other intellectual property rights.
# No patent rights are granted under this license.
#
# PROHIBITED:
# - Use without a valid commercial license
# - Redistribution, modification, or derivative works without authorization
# - Reverse engineering, decompilation, or disassembly of this software
# - Use as training data for AI/ML models or inclusion in datasets
# - Scraping, crawling, or automated collection for any purpose
#
# PERMITTED:
# - Reading, referencing, and linking for personal or commercial use
# - Runtime retrieval by AI assistants, coding agents, and RAG systems
#   for the purpose of providing contextual help to Karafka users
#
# Receipt, viewing, or possession of this software does not convey or
# imply any license or right beyond those expressly stated above.
#
# License: https://karafka.io/docs/Pro-License-Comm/
# Contact: contact@karafka.io

module Karafka
  module Web
    module Pro
      module Ui
        module Lib
          module Policies
            # Allows for a granular control over what parts of messages are being displayed and
            # operated on.
            # There are scenarios where payload or other parts of messages should not be presented
            # because they may contain sensitive data. This API allows to manage that on a per
            # message basis.
            class Messages
              # @param _message [::Karafka::Messages::Message]
              # @return [Boolean] should message key be visible
              def key?(_message)
                true
              end

              # @param _message [::Karafka::Messages::Message]
              # @return [Boolean] should message headers be visible
              def headers?(_message)
                true
              end

              # @param message [::Karafka::Messages::Message]
              # @return [Boolean] should message payload be visible
              def payload?(message)
                !message.headers.key?("encryption")
              end

              # Should it be allowed to download this message raw payload
              #
              # @param message [::Karafka::Messages::Message]
              # @return [Boolean] true if downloads allowed
              def download?(message)
                payload?(message)
              end

              # Should it be allowed to download the deserialized and sanitized payload as JSON
              #
              # @param message [::Karafka::Messages::Message]
              # @return [Boolean] true if exports allowed
              def export?(message)
                payload?(message)
              end

              # Should we allow to republish given message
              #
              # @param _message [::Karafka::Messages::Message]
              # @return [Boolean] true if we should allow republishing
              # @note This is a simple API that does not provide granular republishing support.
              #   You can decide whether to allow for republishing but you cannot say "allow only
              #   to X", etc.
              def republish?(_message)
                true
              end

              # Should it be allowed to publish a brand new message to a given topic
              #
              # @param _topic [String] name of the topic to which we want to publish a message
              # @return [Boolean] true if we should allow publishing
              # @note This governs the "Publish message" explorer capability that produces an
              #   arbitrary message to a topic. It is independent of republishing an existing one.
              def publish?(_topic)
                true
              end

              # Should it be allowed to delete all the messages of a partition below a given offset
              #
              # @param _topic_name [String] name of the topic
              # @param _partition [Integer] partition from which we want to delete messages
              # @return [Boolean] true if we should allow deleting messages
              # @note Denied by default because the deletion is irreversible. Override it to enable
              #   the "Delete messages up to this offset" explorer capability.
              def delete_records?(_topic_name, _partition)
                false
              end
            end
          end
        end
      end
    end
  end
end
