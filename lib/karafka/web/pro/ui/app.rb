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
    # Namespace for all the pro components of the Web UI
    module Pro
      # Pro Web UI components
      module Ui
        # Main Roda Web App that servers all the metrics and stats
        class App < Web::Ui::Base
          # Filtering (search) is a Pro-only feature, so its helpers are mixed in here rather than in
          # the shared OSS base
          include Helpers::FilteringHelper
          include Helpers::TopicsFilteringHelper
          include Helpers::HealthHelper
          include Helpers::ConsumerGroupsHelper
          include Helpers::ClusterHelper
          include Helpers::ActionsHelper
          include Helpers::VirtualPartitionsHelper
          include Helpers::PathsHelper
          include Helpers::PartitionsHelper
          include Helpers::BadgesHelper
          include Helpers::TailwindHelper
          include Helpers::TimeHelper

          opts[:root] = Karafka::Web.gem_root.join("lib/karafka/web/pro/ui")

          instance_exec(&CONTEXT_DETAILS)

          plugin :render, escape: true, engine: "erb", allowed_paths: [
            Karafka::Web.gem_root.join("lib/karafka/web/pro/ui/views"),
            Karafka::Web.gem_root.join("lib/karafka/web/ui/views")
          ]

          plugin :additional_view_directories, [
            Karafka::Web.gem_root.join("lib/karafka/web/ui/views")
          ]

          before do
            assets_path = root_path("assets/#{Karafka::Web::VERSION}/")

            # Always allow assets
            break true if request.path.start_with?(assets_path)
            # If policies extension is not loaded, allow as this is the default
            break true unless Web.config.ui.respond_to?(:policies)
            break true if Web.config.ui.policies.requests.allow?(env)

            # Do not allow if given request violates requests policies
            raise(Errors::Ui::ForbiddenError)
          end

          # Builds the Pro request params, which add the filtering (search) readers on top of the
          # OSS ones. Overriding here keeps the filtering param parsing out of the shared params.
          #
          # @return [Controllers::Requests::Params] curated Pro params
          def params
            Controllers::Requests::Params.new(request.params)
          end

          # Sub-routes for given pieces of the Web UI
          SUB_ROUTES = [
            Routes::Legacy,
            # Asset handling is exactly the same in both cases
            ::Karafka::Web::Ui::Routes::Assets,
            Routes::Dashboard,
            Routes::Consumers,
            Routes::Jobs,
            Routes::Routing,
            Routes::Explorer,
            Routes::RecurringTasks,
            Routes::ScheduledMessages,
            Routes::Health,
            Routes::Cluster,
            Routes::Topics,
            Routes::ConsumerGroups,
            Routes::Errors,
            Routes::DeadLetterQueues,
            Routes::Status,
            Routes::Support,
            Routes::Ux
          ].freeze

          private_constant :SUB_ROUTES

          route do |r|
            r.root { r.redirect root_path("dashboard") }

            SUB_ROUTES.each { |sub_route| sub_route.bind(self, r) }

            nil
          end

          # @return [Karafka::Web::Pro::Ui::Lib::Features] features fetcher
          def features
            Lib::Features
          end
        end
      end
    end
  end
end
