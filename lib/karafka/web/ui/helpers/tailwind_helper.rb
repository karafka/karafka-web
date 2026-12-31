# frozen_string_literal: true

module Karafka
  module Web
    module Ui
      module Helpers
        # Helper for generating tailwind rendering components with Ruby
        # Simplifies many places in the UI
        module TailwindHelper
          # style types of components we support
          TYPES = %i[
            info
            error
            warning
            success
            primary
            secondary
          ].freeze

          # @return [Array<Symbol>] style types of components we support
          def tailwind_types
            TYPES
          end

          # Renders a plain badge with escaped content
          # @param content [Object] badge content
          # @param classes [String] extra css classes
          # @param allow_html [Boolean] render content as is, only for trusted html (helpers output)
          # @return [String] badge html
          def badge(content, classes: "", allow_html: false)
            content = ::Rack::Utils.escape_html(content) unless allow_html

            %(<span class="badge #{classes}">#{content}</span>)
          end

          # Renders a link to with button styling
          # @param name [String] button name
          # @param path [String] path to where to go
          # @param classes [String] extra css classes
          # @param title [String, nil] title (if any)
          # @return [String] button link html
          def link_button(name, path, classes: "", title: nil)
            %(<a href="#{path}" class="btn #{classes}" title="#{title}">#{name}</a>)
          end

          # Renders the button that opens the page a table row leads to. All tables use it, so it
          # looks the same everywhere. It is an icon, like the other buttons of the rows.
          #
          # @param path [String] path to the page
          # @param title [String] what opens, when it is not the page of the row itself
          # @return [String] button link html
          def details_button(path, title: "Details")
            link_button_primary_sm(icon(:info_circle), path, title: title)
          end

          # Renders an action as a link with button styling or, when the action is not available,
          # as a disabled button explaining why. The disabled button has no link to follow and
          # its reason sits in the title of a wrapper, since disabled buttons do not receive
          # pointer events. The wrapper is middle aligned like buttons, so it lines up with them.
          #
          # @param content [String] button html content (icon and label)
          # @param path [String] path to where the action goes when available
          # @param classes [String] extra css classes
          # @param title [String] title describing the action when available
          # @param disabled_reason [String, nil] why the action is not available or nil if it is
          # @return [String] action button html
          def action_link_button(content, path, classes:, title:, disabled_reason: nil)
            unless disabled_reason
              return %(<a href="#{path}" class="btn #{classes}" ) +
                  %(title="#{::Rack::Utils.escape_html(title)}">#{content}</a>)
            end

            %(<span class="inline-flex align-middle" ) +
              %(title="#{::Rack::Utils.escape_html(disabled_reason)}">) +
              %(<button type="button" class="btn #{classes} btn-disabled" disabled>) +
              %(#{content}</button></span>)
          end

          # Renders an icon action of an actions bar as a link or, when the action is not
          # available, as a disabled icon button explaining why. Unavailable actions stay visible
          # so the actions bar keeps its shape and shows what can be done once possible.
          #
          # @param content [String] button html content (icon)
          # @param path [String, nil] path to where the action goes when available
          # @param title [String, nil] title describing the action when available
          # @param disabled_reason [String, nil] why the action is not available or nil if it is
          # @param turbo [Boolean] should the link be followed with Turbo (false for downloads)
          # @return [String] icon action html
          def action_icon_link(content, path, title:, disabled_reason: nil, turbo: true)
            unless disabled_reason
              turbo_attribute = turbo ? "" : ' data-turbo="false"'

              return %(<a href="#{path}" class="btn-action" ) +
                  %(title="#{::Rack::Utils.escape_html(title)}"#{turbo_attribute}>#{content}</a>)
            end

            %(<span class="inline-flex" title="#{::Rack::Utils.escape_html(disabled_reason)}">) +
              %(<button type="button" class="btn-action disabled" disabled>#{content}</button>) +
              %(</span>)
          end

          # Defines various methods for badges and links that simplify defining them without
          # having to provide whole classes scopes always.
          TYPES.each do |type|
            define_method :"badge_#{type}" do |content, classes: "", allow_html: false|
              badge(content, classes: "#{classes} badge-#{type}", allow_html: allow_html)
            end

            define_method :"badge_#{type}_sm" do |content, classes: "", allow_html: false|
              badge(content, classes: "#{classes} badge-#{type} badge-sm", allow_html: allow_html)
            end

            define_method :"link_button_#{type}" do |name, path, classes: ""|
              link_button(name, path, classes: "#{classes} btn-#{type}")
            end

            define_method :"link_button_#{type}_sm" do |name, path, classes: "", title: nil|
              link_button(name, path, classes: "#{classes} btn-#{type} btn-sm", title: title)
            end

            # @param message [String] alert message
            # @return [String] html with alert
            define_method :"alert_#{type}" do |message|
              partial(
                "shared/alerts/#{type}",
                locals: {
                  message: message
                }
              )
            end

            # @param message [String] alert message
            # @return [String] html with alert
            define_method :"alert_box_#{type}" do |title, description = nil, &block|
              description = capture_erb(&block) if block

              inject_erb partial(
                "shared/alerts/box_#{type}",
                locals: {
                  title: title,
                  description: description
                }
              )
            end
          end
        end
      end
    end
  end
end
