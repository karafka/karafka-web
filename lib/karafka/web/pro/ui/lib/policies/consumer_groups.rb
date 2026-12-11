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
            # Consumer groups policies setup class. Allows for limiting what can be done with
            # consumer groups and their committed offsets from the Web UI.
            class ConsumerGroups
              # Should it be allowed to delete the committed offsets of a consumer group for a topic
              #
              # @param _consumer_group_id [String] consumer group whose committed offsets would go
              # @param _topic_name [String] topic for which the offsets would be deleted
              # @return [Boolean] true if we should allow deleting the offsets
              # @note Denied by default because the deletion is irreversible. Override it to enable
              #   the Delete Offsets action of the Health cluster lags and the Routing topic page.
              def delete_offsets?(_consumer_group_id, _topic_name)
                false
              end

              # Should it be allowed to reset the committed offsets of a consumer group
              #
              # @param _consumer_group_id [String] consumer group whose offsets would be moved
              # @return [Boolean] true if we should allow resetting the offsets
              # @note Denied by default because the previous offsets are lost
              def reset_offsets?(_consumer_group_id)
                false
              end

              # Should it be allowed to delete a consumer group
              #
              # @param _consumer_group_id [String] consumer group that would be deleted
              # @return [Boolean] true if we should allow deleting the consumer group
              # @note Denied by default because the deletion is irreversible
              def delete?(_consumer_group_id)
                false
              end

              # Should it be allowed to copy the committed offsets of a consumer group to another
              #
              # @param _consumer_group_id [String] consumer group whose offsets would be copied
              # @return [Boolean] true if we should allow copying the consumer group
              # @note Denied by default because the target consumer group offsets are overwritten
              def copy?(_consumer_group_id)
                false
              end

              # Should it be allowed to rename a consumer group
              #
              # @param _consumer_group_id [String] consumer group that would be renamed
              # @return [Boolean] true if we should allow renaming the consumer group
              # @note Denied by default because the previous consumer group is deleted
              def rename?(_consumer_group_id)
                false
              end
            end
          end
        end
      end
    end
  end
end
