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
      # Loader requires and loads all the pro components only when they are needed
      class Loader
        class << self
          # This loads the pro components into memory in case someone required karafka-web prior
          # to the license usage. This can happen for users with complex require flows, where
          # Karafka license is not part of the standard flow
          #
          # In such cases Web may not notice that Karafka should operate in a Pro mode when it is
          # being required via Zeitwerk. In such cases we load Pro components prior to the setup.
          def load_on_late_setup
            return if defined?(Karafka::Web::Pro::Commanding)

            loader = Zeitwerk::Loader.new
            loader.push_dir(
              File.join(Karafka::Web.gem_root, "lib/karafka/web/pro"),
              namespace: Karafka::Web::Pro
            )

            loader.setup
            loader.eager_load
          end

          # Loads all the Web UI pro components and configures them wherever it is expected
          # @param config [Karafka::Core::Configurable::Node] web config that we can alter with pro
          #   components
          def pre_setup_all(config)
            # Layer Pro-specific Web UI kafka defaults on top of the OSS ones. Mirrors how
            # Karafka::Pro::Loader prepends its defaults injector onto the OSS one.
            Web::Config::DefaultsInjector.singleton_class.prepend(Config::DefaultsInjector)

            # Layer the runtime settings on top of the OSS UI config reads, the same way
            # as the defaults injector above
            Web::Ui::Lib::EffectiveConfig.singleton_class.prepend(Ui::Lib::EffectiveConfig)

            # Expand the config with commanding and MCP configuration
            config.instance_eval do
              setting(:commanding, default: Commanding::Config.config)
              setting(:mcp, default: Mcp::Config.config)
            end

            # Expand the topics config with the trails topic, the shared log of changes, and the
            # settings topic
            config.topics.instance_eval do
              setting(:trails, default: Trails::Config.config)
              setting(:settings, default: Settings::Config.config)
            end

            # Expand UI config with extra search capabilities settings
            config.ui.instance_eval do
              setting(:branding, default: Ui::Lib::Branding::Config.config)
              setting(:policies, default: Ui::Lib::Policies::Config.config)
              setting(:search, default: Ui::Lib::Explorer::Search::Config.config)
              setting(:health, default: Ui::Lib::Health::Config.config)
              setting(:cluster, default: Ui::Lib::Cluster::Config.config)

              setting :settings do
                # Should the settings topic change the MCP and Web UI config at runtime and the
                # Settings page be available. When off, nothing is read and the boot config
                # alone applies
                setting(:active, default: false)
              end

              setting :topics do
                setting :management do
                  # Should we allow users to manage topics (edit config, resize, etc) from the UI
                  setting(:active, default: true)
                end
              end
            end
          end

          # Runs post setup features configuration operations
          #
          # @param config [Karafka::Core::Configurable::Node]
          def post_setup_all(config)
            Commanding.post_setup(config)
            Ui::Lib::Branding.post_setup(config)
            Ui::Lib::Policies.post_setup(config)
            Ui::Lib::Explorer::Search.post_setup(config)
            Ui::Lib::Health.post_setup(config)
            Ui::Lib::Cluster.post_setup(config)
            Trails.post_setup(config)
            Settings.post_setup(config)
            Mcp::Contracts::Config.new.validate!(config.to_h)

            config.commanding.listeners.each do |listener|
              ::Karafka::App.monitor.subscribe(listener)
            end
          end
        end
      end
    end
  end
end
