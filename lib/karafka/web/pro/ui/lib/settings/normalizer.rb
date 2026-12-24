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
          # Namespace for the runtime settings form
          module Settings
            # Turns the raw settings form params into a typed hash
            module Normalizer
              class << self
                # @param params [Karafka::Web::Ui::Controllers::Requests::Params] request params
                # @return [Hash] typed settings form data
                def call(params)
                  tools = params.fetch(:changing_tools, {})

                  # A list is not coerced: the contract refuses it, so such a save shows an error
                  # instead of silently offering no tools
                  tools = tools.transform_values { |value| truthy?(value) } if tools.is_a?(Hash)

                  {
                    version: string_param(params, :version).to_s,
                    changing_tools: tools,
                    messages_active: bool_param(params, :messages_active),
                    commanding_active: bool_param(params, :commanding_active),
                    topics_management_active: bool_param(params, :topics_management_active),
                    internal_topics: select_param(params, :internal_topics),
                    active_topics_cluster_lags_only: select_param(
                      params, :active_topics_cluster_lags_only
                    ),
                    per_page: string_param(params, :per_page),
                    lso_threshold: string_param(params, :lso_threshold),
                    max_visible_payload_size: string_param(params, :max_visible_payload_size)
                  }
                end

                private

                # A checkbox posts on or off when the page offered it and is absent when it did
                # not, so an absent field leaves the stored value alone
                #
                # @param params [Karafka::Web::Ui::Controllers::Requests::Params] request params
                # @param name [Symbol] field name
                # @return [Boolean, nil]
                def bool_param(params, name)
                  value = params.fetch(name, nil)

                  value.nil? ? nil : truthy?(value)
                end

                # A select posts its value and an empty value means the boot value applies
                # again. Anything else than on and off is kept as it is for the contract to
                # refuse it
                #
                # @param params [Karafka::Web::Ui::Controllers::Requests::Params] request params
                # @param name [Symbol] field name
                # @return [Boolean, String, nil]
                def select_param(params, name)
                  case value = params.fetch(name, nil)
                  when nil, "" then value
                  when "on" then true
                  when "off" then false
                  else value
                  end
                end

                # Numbers stay Strings so a refused save can show the typed value again and the
                # contract can refuse a non-number with its message. Invalid UTF-8 is replaced, as
                # matching it against a pattern raises
                #
                # @param params [Karafka::Web::Ui::Controllers::Requests::Params] request params
                # @param name [Symbol] field name
                # @return [String, nil]
                def string_param(params, name)
                  params.fetch(name, nil)&.to_s&.scrub
                end

                # The form posts on or off per checkbox and a field can be absent, so the fields
                # are defaulted in {call} and the truthy values are checked here ourselves
                # instead of using params.bool.
                #
                # @param value [Object] raw param value
                # @return [Boolean]
                def truthy?(value)
                  %w[on yes true].include?(value.to_s)
                end
              end
            end
          end
        end
      end
    end
  end
end
