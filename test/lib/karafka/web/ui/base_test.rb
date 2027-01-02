# frozen_string_literal: true

describe Karafka::Web::Ui::Base do
  include Rack::Test::Methods
  include ControllerHelper

  let(:app) { Karafka::Web::Ui::App }

  let(:monitor) { Karafka.monitor }

  describe "error handling and reporting" do
    let(:controller) do
      stub(run_before_hooks: nil,
        run_after_hooks: nil)
    end

    before do
      Karafka::Web::Ui::Controllers::DashboardController.stubs(:new).returns(controller)
    end

    context "when an unhandled error occurs in the UI" do
      before do
        controller.stubs(:index).raises(StandardError, "Unexpected error in UI")
      end

      it "expect to report the error to Karafka monitoring and show 500 page" do
        captured_event = nil
        captured_payload = nil
        # Capture the real original before installing the singleton so we can
        # call through without a double define_singleton_method redefinition.
        real_instrument = monitor.method(:instrument)
        monitor.define_singleton_method(:instrument) do |*args, **kwargs, &blk|
          if args.first == "error.occurred"
            captured_event = args.first
            captured_payload = args[1].is_a?(Hash) ? args[1] : kwargs
          end
          real_instrument.call(*args, **kwargs, &blk)
        end
        StubHelpers::PASSTHROUGH_REGISTRY << [monitor, :instrument, nil, false]

        get "dashboard"

        assert(captured_event, "Expected monitor.instrument to have been called with 'error.occurred'")
        assert_equal("error.occurred", captured_event)
        assert_equal("web.ui.error", captured_payload[:type])
        assert_kind_of(StandardError, captured_payload[:error])
        assert_equal("Unexpected error in UI", captured_payload[:error].message)

        assert_equal(500, status)
        assert_body("500")
        assert_body("Internal Server Error")
      end
    end

    [EOFError, ArgumentError, RangeError, NoMethodError].each do |error_class|
      context "when the controller raises #{error_class}" do
        before do
          controller.stubs(:index).raises(error_class, "raised outside the params read")
        end

        it "expect to report it and show 500, not the 400 page" do
          reported = false
          real_instrument = monitor.method(:instrument)
          monitor.define_singleton_method(:instrument) do |*args, **kwargs, &blk|
            reported = true if args.first == "error.occurred"
            real_instrument.call(*args, **kwargs, &blk)
          end
          StubHelpers::PASSTHROUGH_REGISTRY << [monitor, :instrument, nil, false]

          get "dashboard"

          assert_equal(500, status)
          assert(reported, "#{error_class} from a controller must be reported, not swallowed as a 400")
        end
      end
    end

    context "when a UI::NotFoundError occurs" do
      before do
        controller.stubs(:index).raises(Karafka::Web::Errors::Ui::NotFoundError, "Not found")
      end

      it "expect not to report the error to Karafka monitoring" do
        stub_and_passthrough(monitor, :instrument)

        monitor.expects(:instrument).never
        get "dashboard"

        assert_equal(404, status)
      end
    end

    context "when a UI::ProOnlyError occurs" do
      before do
        controller.stubs(:index).raises(Karafka::Web::Errors::Ui::ProOnlyError, "Pro only")
      end

      it "expect not to report the error to Karafka monitoring" do
        stub_and_passthrough(monitor, :instrument)

        monitor.expects(:instrument).never
        get "dashboard"

        assert_equal(402, status)
      end
    end

    context "when a UI::ForbiddenError occurs" do
      before do
        controller.stubs(:index).raises(Karafka::Web::Errors::Ui::ForbiddenError, "Forbidden")
      end

      it "expect not to report the error to Karafka monitoring" do
        stub_and_passthrough(monitor, :instrument)

        monitor.expects(:instrument).never
        get "dashboard"

        assert_equal(403, status)
      end
    end

    context "when a RdkafkaError occurs" do
      before do
        controller.stubs(:index).raises(Rdkafka::RdkafkaError.new(1, broker_message: "Kafka error"))
      end

      it "expect not to report the error to Karafka monitoring" do
        stub_and_passthrough(monitor, :instrument)

        monitor.expects(:instrument).never
        get "dashboard"

        assert_equal(404, status)
      end
    end
  end

  describe "session path tracking" do
    let(:env_key) { Karafka::Web.config.ui.sessions.env_key }
    let(:html_headers) { { "HTTP_ACCEPT" => "text/html" } }

    context "when navigating between pages" do
      before do
        get "dashboard", {}, html_headers
        get "consumers", {}, html_headers
      end

      it "expect to store paths with string keys" do
        session = last_request.env[env_key]

        assert_equal("/consumers", session["current_path"])
        assert_equal("/dashboard", session["previous_path"])
        # Ensure symbol keys are not used
        assert_nil(session[:current_path])
        assert_nil(session[:previous_path])
      end
    end

    context "when visiting the first page" do
      before { get "dashboard", {}, html_headers }

      it "expect to set current_path with string key" do
        session = last_request.env[env_key]

        assert_equal("/dashboard", session["current_path"])
        assert_nil(session["previous_path"])
      end
    end
  end

  describe "invalid UTF-8 in request params" do
    let(:env_key) { Karafka::Web.config.ui.sessions.env_key }
    let(:html_headers) { { "HTTP_ACCEPT" => "text/html" } }
    let(:boundary) { "----KarafkaWebTestBoundary" }
    # The URL parser Rack::MockRequest uses on Ruby 3.3 rejects a lone `%`,
    # so the malformed query goes directly into the env.
    let(:malformed_query_headers) { html_headers.merge("QUERY_STRING" => "x=%") }

    # Posts a raw body to an unknown path so only the params check runs, not a controller.
    # @param body [String] raw request body
    # @param content_type [String] request content type
    # @param content_length [Integer] CONTENT_LENGTH to declare, defaults to the body size
    # @return [Integer] response status
    def post_raw(body, content_type, content_length = body.bytesize)
      status, = app.call(
        Rack::MockRequest.env_for(
          "/no-such-page",
          "REQUEST_METHOD" => "POST",
          "CONTENT_TYPE" => content_type,
          "rack.input" => StringIO.new(body),
          "CONTENT_LENGTH" => content_length.to_s,
          "HTTP_SEC_FETCH_SITE" => "same-origin"
        )
      )

      status
    end

    context "when a param value holds invalid UTF-8 bytes" do
      before { get "dashboard?sort=%FF", {}, html_headers }

      it "expect to render the 400 page" do
        assert_equal(400, last_response.status)
        assert_body("400")
        assert_body("Bad request.")
      end
    end

    context "when a nested param value holds invalid UTF-8 bytes" do
      before { get "dashboard?filter[value]=%FF", {}, html_headers }

      it "expect to render the 400 page" do
        assert_equal(400, last_response.status)
        assert_body("Bad request.")
      end
    end

    context "when a top-level param name holds invalid UTF-8 bytes" do
      before { get "dashboard?%FF=1", {}, html_headers }

      it "expect to render the 400 page" do
        assert_equal(400, last_response.status)
        assert_body("Bad request.")
      end
    end

    context "when a nested param name holds invalid UTF-8 bytes" do
      before { get "dashboard?filter[%FF]=1", {}, html_headers }

      it "expect to render the 400 page" do
        assert_equal(400, last_response.status)
        assert_body("Bad request.")
      end
    end

    context "when an array param item holds invalid UTF-8 bytes" do
      before { get "dashboard?search[partitions][]=%FF", {}, html_headers }

      it "expect to render the 400 page" do
        assert_equal(400, last_response.status)
        assert_body("Bad request.")
      end
    end

    context "when an exempt name is used below the top level with an invalid value" do
      before { get "dashboard?filter[key]=%FF", {}, html_headers }

      it "expect to render the 400 page" do
        assert_equal(400, last_response.status)
        assert_body("Bad request.")
      end
    end

    context "when the query holds a malformed percent escape" do
      before { get "dashboard", {}, malformed_query_headers }

      it "expect to render the 400 page" do
        assert_equal(400, last_response.status)
        assert_body("Bad request.")
      end
    end

    context "when an array of hashes param holds the same invalid name twice" do
      before { get "dashboard?a[][%FF]=1&a[][%FF]=2", {}, html_headers }

      it "expect to render the 400 page" do
        assert_equal(400, last_response.status)
        assert_body("Bad request.")
      end
    end

    context "when a param name is used as both a scalar and a hash" do
      before { get "dashboard?a=1&a[b]=2", {}, html_headers }

      it "expect to render the 400 page" do
        assert_equal(400, last_response.status)
        assert_body("Bad request.")
      end
    end

    context "when the root path query holds a malformed percent escape" do
      before { get "/", {}, malformed_query_headers }

      it "expect to render the 400 page instead of the redirect" do
        assert_equal(400, last_response.status)
      end
    end

    context "when an unknown path query holds a malformed percent escape" do
      before { get "no-such-page", {}, malformed_query_headers }

      it "expect to render the 400 page instead of the 404 page" do
        assert_equal(400, last_response.status)
      end
    end

    context "when an asset query holds a malformed percent escape" do
      let(:asset) { "assets/#{Karafka::Web::VERSION}/stylesheets/application.css" }

      it "expect to serve the asset when the query is well formed" do
        get asset, {}, html_headers

        assert_equal(200, last_response.status)
      end

      it "expect to render the 400 page instead of serving the asset" do
        get asset, {}, malformed_query_headers

        assert_equal(400, last_response.status)
      end
    end

    context "when a file upload arrives under a name that is not exempt" do
      let(:upload) do
        tempfile = Tempfile.new(%w[doc .txt])
        tempfile.write("plain text")
        tempfile.rewind
        Rack::Test::UploadedFile.new(tempfile.path, "text/plain", true)
      end

      before { post "dashboard", { "file" => upload, "doc[a]" => upload }, html_headers }

      it "expect to route the request instead of refusing or failing" do
        assert_equal(404, last_response.status)
      end
    end

    context "when a urlencoded body holds the same invalid name twice" do
      before { @status = post_raw("a[][%FF]=1&a[][%FF]=2", "application/x-www-form-urlencoded") }

      it "expect to render the 400 page" do
        assert_equal(400, @status)
      end
    end

    context "when a multipart body is shorter than its Content-Length" do
      before do
        body = "--#{boundary}\r\nContent-Disposition: form-data; name=\"a\"\r\n\r\nvalue"
        @status = post_raw(body, "multipart/form-data; boundary=#{boundary}", body.bytesize + 500)
      end

      it "expect to render the 400 page" do
        assert_equal(400, @status)
      end
    end

    context "when a multipart part declares a non ASCII-compatible charset" do
      before do
        body = <<~BODY.gsub("\n", "\r\n")
          --#{boundary}
          Content-Disposition: form-data; name="a"
          Content-Type: text/plain; charset=UTF-16LE

          \xFF\xFE
          --#{boundary}--
        BODY

        @status = post_raw(body, "multipart/form-data; boundary=#{boundary}")
      end

      it "expect to render the 400 page" do
        assert_equal(400, @status)
      end
    end

    context "when a multipart boundary is longer than Rack allows" do
      before do
        long = "Z" * 71
        body = "--#{long}\r\nContent-Disposition: form-data; name=\"a\"\r\n\r\nv\r\n--#{long}--\r\n"

        @status = post_raw(body, "multipart/form-data; boundary=#{long}")
      end

      it "expect to render the 400 page" do
        assert_equal(400, @status)
      end
    end

    context "when a multipart part header has no semicolon" do
      before do
        body = "--#{boundary}\r\nContent-Disposition: form-data\r\n\r\n\xFF\r\n--#{boundary}--\r\n"

        @status = post_raw(body, "multipart/form-data; boundary=#{boundary}")
      end

      it "expect to render the 400 page" do
        assert_equal(400, @status)
      end
    end

    context "when a multipart POST with a headerless part is refused" do
      before do
        stub_and_passthrough(monitor, :instrument)
      end

      it "expect not to report the error to Karafka monitoring" do
        monitor.expects(:instrument).never

        body = "--#{boundary}\r\nContent-Disposition: form-data\r\n\r\n\xFF\r\n--#{boundary}--\r\n"

        assert_equal(400, post_raw(body, "multipart/form-data; boundary=#{boundary}"))
      end
    end

    context "when a POST with an unparseable body is refused" do
      before do
        stub_and_passthrough(monitor, :instrument)
      end

      it "expect not to report the error to Karafka monitoring" do
        monitor.expects(:instrument).never

        assert_equal(400, post_raw("a[][%FF]=1&a[][%FF]=2", "application/x-www-form-urlencoded"))
      end
    end

    context "when a request with a malformed escape is refused" do
      before do
        stub_and_passthrough(monitor, :instrument)
      end

      it "expect not to report the error to Karafka monitoring" do
        monitor.expects(:instrument).never

        get "dashboard", {}, malformed_query_headers

        assert_equal(400, last_response.status)
      end
    end

    context "when a request with invalid UTF-8 is refused" do
      before do
        stub_and_passthrough(monitor, :instrument)
      end

      it "expect not to report the error to Karafka monitoring" do
        monitor.expects(:instrument).never

        get "dashboard?sort=%FF", {}, html_headers

        assert_equal(400, last_response.status)
      end
    end

    context "when a refused request follows a valid page visit" do
      before do
        get "dashboard", {}, html_headers
        get "consumers?sort=%FF", {}, html_headers
      end

      it "expect not to store the refused path in the session" do
        assert_equal(400, last_response.status)

        get "routing", {}, html_headers
        session = last_request.env[env_key]

        assert_equal("/routing", session["current_path"])
        assert_equal("/dashboard", session["previous_path"])
      end
    end

    context "when a param value holds valid non-ASCII text" do
      before { get "dashboard?sort=%C5%BC", {}, html_headers }

      it "expect to render the page" do
        assert_equal(200, last_response.status)
      end
    end

    %w[
      payload
      payload_file
      key
      headers
    ].each do |name|
      context "when the top-level #{name} holds invalid UTF-8 bytes" do
        before { get "dashboard?#{name}=%FF", {}, html_headers }

        it "expect to render the page" do
          assert_equal(200, last_response.status)
        end
      end
    end
  end
end
