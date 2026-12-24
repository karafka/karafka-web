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
      module Mcp
        module Tools
          # Moves the consumer group offset of a partition, as the Web UI partition offset edit
          # action
          class SeekPartition < ConsumersCommand
            tool(
              "karafka_seek_partition",
              <<~TEXT.tr("\n", " ").strip,
                Moves a consumer group to another offset on one partition, on the process that
                consumes it. Moving forward skips messages and moving back processes them again.
                Take the current offsets from karafka_partitions. The process applies it
                asynchronously: call karafka_command_results with the returned command_offset to
                check the outcome.
              TEXT
              contract: Contracts::PartitionSeek.new,
              operation: :produce,
              destructive: true,
              properties: TOPIC_PROPERTIES.merge(PARTITION_PROPERTIES).merge(
                offset: { type: "integer", minimum: 0, description: "Offset to move to" },
                prevent_overtaking: {
                  type: "boolean",
                  description: "Do not move when the consumer is already past the offset"
                },
                force_resume: {
                  type: "boolean",
                  description: "Resume the partition after moving when it is paused"
                }
              ),
              required: %w[consumer_group_id topic_name partition offset]
            )

            # @return [Array(String, String)] Web UI request of the matching action
            def ui_request
              ["PUT", "/consumers/#{target_path}/offset"]
            end

            private

            # @return [Hash] command built from the arguments
            def command
              Ui::Lib::Consumers::Commands::Transform.partition_seek(seek_form)
            end

            # @return [Hash] Web UI offset form from the arguments
            def seek_form
              form = Ui::Lib::Consumers::Commands::Normalizer.seek(
                offset: @arguments.fetch(:offset).to_s,
                prevent_overtaking: @arguments[:prevent_overtaking].to_s,
                force_resume: @arguments[:force_resume].to_s
              )

              validate_form(Ui::Lib::Consumers::Commands::Contracts::Seek, form)

              form.merge(target)
            end
          end
        end
      end
    end
  end
end
