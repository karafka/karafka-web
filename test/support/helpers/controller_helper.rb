# frozen_string_literal: true

# Extra methods for controller helpers
module ControllerHelper
  include Karafka::Web::Tracking::Helpers::ErrorInfo

  # @return [String] response body
  def body
    response.body
  end

  # @return [Hash] response headers
  def headers
    response.headers
  end

  # @return [Hash] sanitized flash messages hash or nil if none
  # @note We sanitize it because of auto-wrapping of some parts with bold
  def flash
    env_key = Karafka::Web.config.ui.sessions.env_key

    last_request
      .env[env_key]["_flash"]
      .transform_values { |value| value.gsub("<strong>", "").gsub("</strong>", "") }
  end

  # @return [Karafka::Core::Configurable::Node] topics config node
  def topics_config
    Karafka::Web.config.topics
  end

  # @return [Rack::MockResponse] mock rack response
  def response
    last_response
  end

  # @return [String]
  def only_pro_feature
    "This feature is available only to"
  end

  # @return [String] Message we display for offsets without user data
  def compacted_or_transactional_offset
    <<~MSG.tr("\n", " ").strip
      This offset does not contain any data.
      The message may have been compacted or is a system entry.
    MSG
  end

  # @return [Integer] http response status
  def status
    response.status
  end

  # Asserts that the response body includes the expected string
  # @param expected [String] expected substring
  def assert_body(expected)
    assert_includes(body, expected)
  end

  # Refutes that the response body includes the expected string
  # @param expected [String] expected substring
  def refute_body(expected)
    refute_includes(body, expected)
  end

  # Asserts that the title of the page is exactly the expected one
  # @param expected [String] expected title
  def assert_title(expected)
    assert_equal(expected, body[%r{<h1 class="page-title[^"]*">(.*?)</h1>}m, 1].to_s.strip)
  end

  # @param number [Integer] amount, such as a lag or a number of messages
  # @return [String] the amount as the pages show it, comparable with the response body
  def amount(number)
    number.to_s.gsub(/(\d)(?=(\d{3})+\z)/, "\\1\u00A0").dup.force_encoding(body.encoding)
  end

  # Asserts that the response is successful (2xx), printing the actual status and a body excerpt
  # on failure instead of a bare "Expected false to be truthy". A plain `assert(response.ok?)`
  # gives no clue whether a failure is a 404, a 500, or something else, which makes intermittent
  # CI-only failures much harder to diagnose than they need to be.
  #
  # On a 500, also includes every actual exception (class, message, trimmed backtrace, and the
  # Rdkafka error code when applicable) captured via the `error.occurred` monitor event (see
  # `LastUiError` in test_helper.rb) instead of just the generic static error page body, which is
  # otherwise the only thing a failure here shows.
  def assert_ok
    message = "Expected a successful response, got #{status}. Body excerpt: #{body[0, 500].inspect}"
    message += captured_errors_report

    assert(response.ok?, message)
  end

  # Issues a GET to `path` with the filtering (and optionally sorting/pagination) query params
  # built for you, so specs don't have to hand-assemble `?filter[field]=...&filter[value]=...`
  # strings over and over.
  #
  # @param path [String] base path without a query string
  # @param keyword [String, Symbol, nil] a plain search keyword (`?filter=keyword`); or, when
  #   `value` is also given, the name of the field to scope the filter to
  # @param value [String, nil] when present, scopes the filter to the `keyword` field
  #   (`?filter[field]=keyword&filter[value]=value`)
  # @param sort [String, nil] sort clause, e.g. `"id desc"` (rendered as `sort=id+desc`)
  # @param page [Integer, nil] page number
  # @param field [Hash] shorthand for a single field-scoped filter, e.g. `id: "web-a"` →
  #   `?filter[field]=id&filter[value]=web-a`
  #
  # @example plain keyword
  #   get_filtered("consumers/overview", "web-a")
  # @example field-scoped (shorthand)
  #   get_filtered("consumers/overview", id: "web-a")
  # @example field-scoped (dynamic field name)
  #   get_filtered("consumers/controls", field, matching_value)
  # @example combined with sort + pagination
  #   get_filtered("consumers/overview", id: "match-me", sort: "id desc", page: 2)
  def get_filtered(path, keyword = nil, value = nil, sort: nil, page: nil, **field)
    params = {}

    if field.any?
      name, val = field.first
      params["filter"] = { "field" => name.to_s, "value" => val }
    elsif !value.nil?
      params["filter"] = { "field" => keyword.to_s, "value" => value }
    elsif !keyword.nil?
      params["filter"] = keyword
    end

    params["sort"] = sort if sort
    params["page"] = page if page

    query = Rack::Utils.build_nested_query(params)

    get(query.empty? ? path : "#{path}?#{query}")
  end

  # @return [String] breadcrumbs string part to match for presence
  def breadcrumbs
    '<div class="breadcrumbs">'
  end

  # @return [String] pagination matching string
  def pagination
    'id="pagination"'
  end

  # @return [String] no results on pagination string
  def no_meaningful_results
    "first page to get meaningful results"
  end

  # Unavailable icon actions stay visible as a disabled button wrapped in a span carrying the
  # reason, since a disabled button does not receive pointer events
  #
  # @param reason [String] why the action is not available
  # @return [String] disabled icon action matching string
  def disabled_action(reason)
    %(<span class="inline-flex" title="#{reason}">) +
      '<button type="button" class="btn-action disabled" disabled>'
  end

  private

  # @return [String] formatted report of all Web UI errors captured during this test via
  #   `LastUiError` (empty string if none were captured)
  def captured_errors_report
    LastUiError.errors.map { |error| format_captured_error(error) }.join
  end

  # @param error [StandardError] captured error to format
  # @return [String] single formatted error report with a trimmed backtrace (app/gem root paths
  #   stripped, same formatting as what would show up on the Errors UI page for this error)
  # @note `Rdkafka::RdkafkaError` is deliberately not special-cased here: the production error
  #   handler already converts it to a 404 before it ever reaches the `error.occurred`
  #   instrumentation this capture relies on, so it can never actually be one of these.
  def format_captured_error(error)
    _klass, message, backtrace = extract_error_info(error)

    "\nCaptured error: #{error.class}: #{message}\n#{backtrace.lines.first(15).join}"
  end
end
