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
        module Controllers
          # Runtime settings of the Web UI and the MCP server, applied on top of the boot config
          class SettingsController < BaseController
            # Displays the settings in effect and the form to change them
            def show
              features.settings!

              @document = Pro::Settings::Store.current
              @boot_tools = Mcp::Presets.tools(::Karafka::Web.config.mcp.changing_tools)
              @boot_messages = ::Karafka::Web.config.mcp.messages.active
              @effective = Pro::Settings.effective
              @boot = boot_values
              # When the topic cannot be read the page still shows the last settings this
              # process applied, in the disabled form
              applied = Pro::Settings::Store.applied
              @stored = applied ? applied[:settings] : {}

              render
            end

            # Saves what the form offered, when the settings policy allows it
            #
            # @param env [Hash] Rack env of the request, for the settings policy and the trail
            def update(env)
              # Each process caches the record for up to a minute. The clear makes the version
              # check and the policy judge the newest record, not a cached one: a form rendered
              # from a newer save then gets its policy decision, not a stale-cache conflict
              Pro::Settings::Store.clear

              show

              raise Errors::Ui::ForbiddenError unless @document

              form = Lib::Settings::Normalizer.call(params)
              @errors = Lib::Settings::Contracts::Form.new.call(form).errors
              # The re-rendered page shows what was posted, so a refused save does not silently
              # drop the fields to their stored values
              @form = form

              return show unless @errors.empty?

              begin
                # Without the version check a stale form would overwrite newer changes or get a
                # policy refusal instead of the "changed by someone else" flash
                raise Errors::Settings::ConflictError unless @document[:version] == form[:version].to_i

                requested = Lib::Settings::Transform.call(
                  @document[:settings],
                  form,
                  ::Karafka::Web.config
                )

                current = Pro::Settings.effective(@document)
                after_save = Pro::Settings.effective(@document.merge(settings: requested))

                unless ::Karafka::Web.config.ui.policies.settings.change?(env, current, after_save)
                  raise Errors::Ui::ForbiddenError
                end

                Pro::Settings::Store.save(requested, @document[:version], actor(env))
              rescue Errors::Settings::ConflictError
                return redirect(
                  "settings",
                  error: "Settings were changed by someone else in the meantime. Review and try again"
                )
              rescue Errors::Settings::UnavailableError, WaterDrop::Errors::ProduceError
                return redirect("settings", error: "Settings could not be saved")
              end

              redirect("settings", success: "Settings successfully saved")
            end

            private

            # @return [Hash] the boot config values the page shows as the boot defaults
            def boot_values
              config = ::Karafka::Web.config

              {
                commanding: config.commanding.active,
                topics_management: config.ui.topics.management.active,
                internal_topics: config.ui.visibility.internal_topics,
                lags_only: config.ui.visibility.active_topics_cluster_lags_only,
                per_page: config.ui.per_page,
                lso_threshold: config.ui.lso_threshold,
                max_visible_payload_size: config.ui.max_visible_payload_size
              }
            end

            # @param env [Hash] Rack env of the request
            # @return [Hash] request details of who changed the settings. Rack servers pass
            #   header values as binary strings, so they are made UTF-8 for the JSON trail
            def actor(env)
              {
                remote_ip: env["REMOTE_ADDR"],
                user_agent: env["HTTP_USER_AGENT"]&.dup&.force_encoding(Encoding::UTF_8)&.scrub
              }
            end
          end
        end
      end
    end
  end
end
