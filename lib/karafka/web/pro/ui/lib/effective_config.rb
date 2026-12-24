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
          # Prepended onto the OSS {Web::Ui::Lib::EffectiveConfig}: returns the values stored
          # in the runtime settings and the boot config values when the settings do not store
          # them. `false` is a value, so the overlay falls back to `super` only on `nil`
          module EffectiveConfig
            # @return [Boolean] are internal topics visible: the stored value or the boot one
            def internal_topics?
              value = Pro::Settings.override(:ui, :visibility, :internal_topics)

              value.nil? ? super : value
            end

            # @return [Boolean] are the cluster lags limited to the active topics: the stored
            #   value or the boot one
            def active_topics_cluster_lags_only?
              value = Pro::Settings.override(:ui, :visibility, :active_topics_cluster_lags_only)

              value.nil? ? super : value
            end

            # @return [Integer] number of elements per page: the stored value or the boot one
            def per_page
              value = Pro::Settings.override(:ui, :per_page)

              value.nil? ? super : value
            end

            # @return [Integer] the last stable offset threshold: the stored value or the boot one
            #
            # @note Reads the applied document and digs with literal keys instead of
            #   {Pro::Settings.override}: sorting partitions by their LSO state reads it for each
            #   of them and the splat Array allocation of a path would show up there.
            def lso_threshold
              document = Pro::Settings::Store.applied

              return super unless document

              value = document.dig(:settings, :ui, :lso_threshold)

              value.nil? ? super : value
            end

            # @return [Integer] the max visible payload size: the stored value or the boot one
            def max_visible_payload_size
              value = Pro::Settings.override(:ui, :max_visible_payload_size)

              value.nil? ? super : value
            end
          end
        end
      end
    end
  end
end
