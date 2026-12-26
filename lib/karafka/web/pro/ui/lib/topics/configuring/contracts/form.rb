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
          module Topics
            module Configuring
              # Namespace for the topic configuration form contracts
              module Contracts
                # Validates the topic configuration form. Guards against submitting an empty value
                # before we reach out to the broker with an `alter configs` request.
                class Form < Web::Contracts::Base
                  configure do |config|
                    config.error_messages = YAML.safe_load_file(
                      File.join(Karafka::Web.gem_root, "config", "locales", "pro_errors.yml")
                    ).fetch("en").fetch("validations").fetch("configuring_form")
                  end

                  required(:property_value) { |val| val.is_a?(String) && !val.empty? }

                  # The value goes to the broker as text. Form values arrive UTF-8-tagged and the
                  # contract base re-tags the ones holding invalid byte sequences as binary for
                  # validation (see Web::Contracts::Base), so a non-UTF-8 string here means the
                  # submitted value contained invalid bytes. Refusing them here keeps them from
                  # reaching the broker, whose binary-tagged rejection text would then mix with
                  # the UTF-8 form values.
                  virtual do |data|
                    value = data[:property_value]

                    next unless value.is_a?(String)
                    next if value.encoding == Encoding::UTF_8

                    [[%i[property_value], :invalid_encoding]]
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
