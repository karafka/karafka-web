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
          # Module that aliases our features in the UI for controllers and views to simplify
          # features checks
          module Features
            class << self
              # @return [Boolean] is commanding turned on: the boot config and not turned off
              #   by the runtime settings
              def commanding?
                return false unless ::Karafka::Web.config.commanding.active

                Pro::Settings.override(:commanding, :active) != false
              end

              # Ensures that commanding is on.
              # @raise [Karafka::Web::Errors::Ui::ForbiddenError] raised when commanding is off
              def commanding!
                return if commanding?

                forbidden!
              end

              # @return [Boolean] is commanding off because the runtime settings turned it off
              #   while the boot config keeps it on
              def commanding_off_at_runtime?
                return false unless ::Karafka::Web.config.commanding.active

                Pro::Settings.override(:commanding, :active) == false
              end

              # @return [Boolean] are topics managements turned on: the boot config and not
              #   turned off by the runtime settings
              def topics_management?
                return false unless Karafka::Web.config.ui.topics.management.active

                Pro::Settings.override(:ui, :topics, :management, :active) != false
              end

              # @raise [Karafka::Web::Errors::Ui::ForbiddenError] raised when topic management is
              #   off
              def topics_management!
                return if topics_management?

                forbidden!
              end

              # @return [Boolean] are topics management off because the runtime settings turned
              #   them off while the boot config keeps them on
              def topics_management_off_at_runtime?
                return false unless Karafka::Web.config.ui.topics.management.active

                Pro::Settings.override(:ui, :topics, :management, :active) == false
              end

              # @return [Boolean] are the runtime settings turned on
              def settings?
                Karafka::Web.config.ui.settings.active
              end

              # @raise [Karafka::Web::Errors::Ui::ForbiddenError] raised when the runtime settings
              #   are off
              def settings!
                return if settings?

                forbidden!
              end

              private

              # Raises the forbidden error
              def forbidden!
                raise Errors::Ui::ForbiddenError
              end
            end
          end
        end
      end
    end
  end
end
