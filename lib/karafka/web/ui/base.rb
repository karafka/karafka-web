# frozen_string_literal: true

module Karafka
  module Web
    module Ui
      # Base Roda application
      class Base < Roda
        include Helpers::PathsHelper
        include Helpers::ApplicationHelper
        include Helpers::BadgesHelper
        include Helpers::ErrorsHelper
        include Helpers::FormattingHelper
        include Helpers::PartitionsHelper
        include Helpers::RowStatesHelper
        include Helpers::SortingHelper
        include Helpers::TimeHelper
        include Helpers::TopicsHelper
        include Helpers::TailwindHelper

        # Details that need to be evaluated in the context of OSS or Pro web UI.
        # If those would be evaluated in the base, they would not be initialized as expected
        CONTEXT_DETAILS = lambda do
          plugin(
            :public,
            root: Karafka::Web.gem_root.join("lib/karafka/web/ui/public"),
            # Cache all static files for the end user for as long as possible
            # We can do it because we ship per version assets so they invalidate with gem bumps
            headers: { "Cache-Control" => "max-age=31536000, immutable" },
            gzip: true,
            brotli: true
          )
          plugin :render_each
          plugin :partials
          # The secret here will be reconfigured after Web UI configuration setup
          # This is why we assign here a random value as it will have to be changed by the end
          # user to make the Web UI work.
          plugin(
            :sessions,
            key: "_karafka_session",
            env_key: "karafka.session",
            secret: SecureRandom.hex(64),
            # Roda defaults to `#to_json`, which ActiveSupport overrides and which fails
            # with json 3 on ActiveSupport 7.2.0-7.2.3 and 8.0
            serializer: ->(data) { Web::Json.generate(data) }
          )
        end

        # Templates are UTF-8. Without this they are read in the default external encoding, which
        # is US-ASCII under a C/POSIX locale, and a non-ASCII byte in a view makes it fail
        plugin :render, escape: true, engine: "erb", template_opts: { default_encoding: Encoding::UTF_8 }
        plugin :run_append_slash
        plugin :error_handler
        plugin :not_found
        plugin :hooks
        plugin :flash
        plugin :path
        plugin :capture_erb
        plugin :content_for
        plugin :inject_erb
        plugin :all_verbs
        # CSRF protection using Sec-Fetch-Site header (replaces route_csrf)
        # Must be loaded in Base so check_sec_fetch_site! is available in before hook
        plugin :sec_fetch_site_csrf, csrf_failure: :raise

        # Based on
        # https://github.com/sidekiq/sidekiq/blob/ae6ca119/lib/sidekiq/web/application.rb#L8
        plugin :content_security_policy do |csp|
          csp.default_src "'self' https: http:"
          csp.child_src "'self'"
          csp.connect_src "'self' https: http: wss: ws:"
          csp.font_src "'self' https: http:"
          csp.frame_src "'self'"
          csp.img_src "'self' https: http: data:"
          csp.manifest_src "'self'"
          csp.media_src "'self'"
          csp.object_src "'none'"
          csp.script_src "'self' https: http:"
          csp.style_src "'self' https: http: 'unsafe-inline'"
          csp.worker_src "'self'"
          csp.base_uri "'self'"
        end

        plugin :custom_block_results

        handle_block_result Controllers::Responses::Render do |result|
          render_response(result)
        end

        # Redirect either to referer back or to the desired path
        handle_block_result Controllers::Responses::Redirect do |result|
          # Map redirect flashes (if any) to Roda flash messages
          result.flashes.each { |key, value| flash[key] = value }

          path = case result.path
          when :back
            session["current_path"]
          when :previous
            session["previous_path"]
          else
            root_path(result.path)
          end

          response.redirect path || root_path
        end

        handle_block_result Controllers::Responses::File do |result|
          response.headers["Content-Type"] = "application/octet-stream"
          response.headers["Content-Disposition"] = "attachment; filename=\"#{result.file_name}\""
          response.write result.content
        end

        # Catch all unhandled exceptions, report them to Karafka monitoring, and display error page
        plugin :error_handler do |e|
          @error = true

          case e
          when Errors::Ui::BadRequestError
            response.status = 400
            view "shared/exceptions/bad_request"
          when Errors::Ui::ProOnlyError
            response.status = 402
            view "shared/exceptions/pro_only"
          when Errors::Ui::ForbiddenError,
               Roda::RodaPlugins::SecFetchSiteCsrf::CsrfFailure
            response.status = 403
            view "shared/exceptions/not_allowed"
          when Errors::Ui::NotFoundError
            response.status = 404
            view "shared/exceptions/not_found"
          when ::Rdkafka::RdkafkaError
            response.status = 404
            view "shared/exceptions/not_found"
          else
            # Report unhandled errors to Karafka monitoring
            ::Karafka.monitor.instrument(
              "error.occurred",
              error: e,
              caller: self,
              type: "web.ui.error"
            )

            # For all other unhandled errors, show a generic error page
            response.status = 500
            view "shared/exceptions/unhandled_error"
          end
        end

        not_found do
          @error = true
          response.status = 404
          view "shared/exceptions/not_found"
        end

        # Request names whose values may hold invalid UTF-8: Kafka payloads, keys and headers
        # can be binary
        PARAMS_ENCODING_EXEMPT_NAMES = %w[
          payload
          payload_file
          key
          headers
        ].freeze

        private_constant :PARAMS_ENCODING_EXEMPT_NAMES

        # Errors `request.params` can raise when the query or the body cannot be parsed. Rack 3.1+
        # tags most of them with `Rack::BadRequest`; older Rack does not and some are core classes,
        # so we rescue them only around the params read, never in the error handler.
        PARAMS_PARSE_ERRORS = (
          [
            ArgumentError,
            EncodingError,
            EOFError,
            # Rack's multipart parser raises this on a malformed part header, e.g. a
            # Content-Disposition without a `;`. Only the params read is guarded, so it never
            # hides a NoMethodError from the application.
            NoMethodError,
            RangeError,
            ::Rack::Utils::ParameterTypeError
          ] +
            if defined?(::Rack::BadRequest)
              [::Rack::BadRequest]
            else
              %w[
                MultipartPartLimitError
                MultipartTotalPartLimitError
                Error
              ].filter_map do |name|
                ::Rack::Multipart.const_get(name) if ::Rack::Multipart.const_defined?(name, false)
              end
            end
        ).freeze

        private_constant :PARAMS_PARSE_ERRORS

        before do
          check_sec_fetch_site!
          check_params_encoding!(parse_params)
          store_paths_history(request, session)
        end

        plugin :class_matchers
        plugin :symbol_matchers

        # Time matcher with optional hours, minutes and seconds
        TIME_MATCHER = %r{(\d{4}-\d{2}-\d{2}/?(\d{2})?(:\d{2})?(:\d{2})?)}

        private_constant :TIME_MATCHER

        # Match a date-time. Useful for time-related routes
        # @note In case the date-time is invalid, raise and render 404
        # @note The time component is optional as `Time#parse` will fallback to lowest time
        #   available, so we can build only date based lookups
        class_matcher(Time, TIME_MATCHER) do |*datetime|
          [Time.parse(datetime[0])]
        rescue ArgumentError
          raise Errors::Ui::NotFoundError
        end

        # Partitions ids cannot be bigger than 32 bit C int. We use this matcher to ensure we
        # only support that big partition numbers. Otherwise librdkafka would crash.
        symbol_matcher :partition_id, /(\d{1,14})/ do |value|
          int_value = value.to_i

          raise Errors::Ui::NotFoundError unless int_value.between?(0, 2_147_483_647)

          [int_value]
        end

        # Kafka group ids may hold any character, so links encode them as one path segment.
        # A malformed escape or invalid UTF-8 renders 404.
        symbol_matcher :consumer_group_id, %r{([^/]+)} do |value|
          decoded = URI.decode_uri_component(value)

          raise Errors::Ui::NotFoundError, value unless decoded.valid_encoding?

          [decoded]
        rescue ArgumentError
          raise Errors::Ui::NotFoundError, value
        end

        # Allows us to build current path with additional params + it merges existing params into
        # the query data. Query data takes priority over request params.
        # query_data - query params we want to add to the current path
        path :current do |query_data = {}|
          # Merge existing request parameters with new query data
          merged_params = deep_merge(request.params, query_data)

          # Flatten the merged parameters
          flattened_params = flatten_params("", merged_params)

          # Build the query string from the flattened parameters
          query_string = URI.encode_www_form(flattened_params)

          # Construct the full path with query string
          [request.path, query_string].compact.join("?")
        end

        # Builds the path of a pagination link to the given offset or page.
        # Single message views (explorer, errors) end their path with the message offset, so we
        # link to the other message path directly. The offset param would only redirect there,
        # which makes Turbo render the page twice.
        # offset - offset or page the link should lead to
        path :pagination do |offset|
          single_message = @pagination.is_a?(Lib::Paginations::WatermarkOffsetsBased)

          next current_path(@pagination.offset_key => offset) unless single_message
          next current_path(@pagination.offset_key => offset) unless request.path.match?(%r{/\d+\z})

          params = request.params.except(@pagination.offset_key)
          query_string = URI.encode_www_form(flatten_params("", params))

          [
            request.path.sub(%r{/\d+\z}, "/#{offset}"),
            (query_string unless query_string.empty?)
          ].compact.join("?")
        end

        # Builds a consumer instance with all needed details
        # @param consumer_class [Class]
        def build(consumer_class)
          Controllers::Requests::ExecutionWrapper.new(
            consumer_class.new(params, session)
          )
        end

        # Sets appropriate template variables based on the response object and renders the
        # expected view
        # @param response [Karafka::Web::Ui::Controllers::Responses::Data] response data object
        def render_response(response)
          response.attributes.each do |key, value|
            instance_variable_set(
              :"@#{key}", value
            )
          end

          view(response.path)
        end

        # @return [Karafka::Web::Ui::Controllers::Requests::Params] curated params
        def params
          Controllers::Requests::Params.new(request.params)
        end

        private

        # Reads and parses the request parameters.
        # @return [Hash] request parameters with their query and body parsed
        # @raise [Errors::Ui::BadRequestError] when Rack cannot parse the query or the body, so we
        #   render the 400 page instead of a reported 500. Only this read is guarded: an error of
        #   the same class raised by a controller still reaches the reported 500 branch.
        def parse_params
          request.params
        rescue *PARAMS_PARSE_ERRORS
          raise Errors::Ui::BadRequestError
        end

        # Refuses requests holding text that is not valid UTF-8, because such values cannot be
        # matched, sorted or displayed and would fail deep inside the page rendering.
        # @param request_params [Hash] raw request parameters
        # @note Only top-level names are exempted. Names and values nested below are always checked.
        def check_params_encoding!(request_params)
          request_params.each do |name, value|
            raise Errors::Ui::BadRequestError, name unless name.valid_encoding?
            next if PARAMS_ENCODING_EXEMPT_NAMES.include?(name)
            next if valid_params_encoding?(value)

            raise Errors::Ui::BadRequestError, name
          end
        end

        # @param value [Object] a param value, possibly a nested Hash or Array
        # @return [Boolean] true when the value and everything nested in it is valid UTF-8.
        #   Names of nested hashes go through the same check. Non-string names and values are
        #   always accepted: a multipart upload arrives as a Hash with Symbol keys.
        def valid_params_encoding?(value)
          case value
          when Hash
            value.all? { |name, val| valid_params_encoding?(name) && valid_params_encoding?(val) }
          when Array
            value.all? { |val| valid_params_encoding?(val) }
          when String
            value.valid_encoding?
          else
            true
          end
        end

        # Stores history about visited paths. Useful for redirecting users back when needed.
        # @param request [Karafka::Web::Ui::App::RodaRequest]
        # @param session [Object] session object (Rails or Rack)
        def store_paths_history(request, session)
          # Code below tracks previous paths so we can use it to redirect users back
          return unless request.get?
          return unless request.env["HTTP_ACCEPT"]&.include?("text/html")

          requested_path = request.path

          if session["current_path"].nil?
            session["current_path"] = requested_path

            return
          end

          return if request.path == session["current_path"]

          # When navigating to a different page
          session["previous_path"] = session["current_path"]
          session["current_path"] = requested_path
        end
      end
    end
  end
end
