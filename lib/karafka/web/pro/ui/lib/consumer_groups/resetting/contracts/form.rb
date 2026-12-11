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
          module ConsumerGroups
            module Resetting
              # Namespace for the offsets reset form contracts
              module Contracts
                # Validates the offsets reset form. The offset or the timestamp is checked only
                # when the offset type needs it.
                #
                # @note The topic is checked against `topic_names` (topics the consumer group has
                #   committed offsets for) when they are supplied alongside the form fields.
                class Form < Web::Contracts::Base
                  # Kafka offsets and timestamps are signed 64-bit integers
                  MAX_INT64 = (2**63) - 1

                  # Fields holding the value of the offset types that need one
                  VALUE_FIELDS = { "offset" => :offset, "timestamp" => :timestamp }.freeze

                  private_constant :MAX_INT64, :VALUE_FIELDS

                  configure do |config|
                    config.error_messages = YAML.safe_load_file(
                      File.join(Karafka::Web.gem_root, "config", "locales", "pro_errors.yml")
                    ).fetch("en").fetch("validations").fetch("resetting_form")
                  end

                  required(:topic) { |val| val.is_a?(String) }
                  required(:offset_type) { |val| %w[earliest latest timestamp offset].include?(val) }
                  required(:offset) { |val| val.is_a?(String) }
                  required(:timestamp) { |val| val.is_a?(String) }

                  virtual do |data|
                    topic = data[:topic]
                    topic_names = data[:topic_names]

                    next if topic_names.nil?
                    next unless topic.is_a?(String)
                    next if topic.empty? || topic_names.include?(topic)

                    [[%i[topic], :unknown]]
                  end

                  virtual do |data|
                    field = VALUE_FIELDS[data[:offset_type]]
                    value = data[field]

                    # Offset types without a value (earliest and latest) have no field to check
                    next unless value.is_a?(String)
                    next if value.match?(/\A\d+\z/) && value.to_i <= MAX_INT64

                    [[[field], :format]]
                  end
                end
              end
            end
          end
        end
      end
    end
  end
end
