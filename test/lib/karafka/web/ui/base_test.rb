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
      before { get "dashboard?x=%", {}, html_headers }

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

    context "when the root path query holds a malformed percent escape" do
      before { get "/?x=%", {}, html_headers }

      it "expect to render the 400 page instead of the redirect" do
        assert_equal(400, last_response.status)
      end
    end

    context "when an unknown path query holds a malformed percent escape" do
      before { get "no-such-page?x=%", {}, html_headers }

      it "expect to render the 400 page instead of the 404 page" do
        assert_equal(400, last_response.status)
      end
    end

    context "when an asset query holds a malformed percent escape" do
      before { get "javascripts/application.min.js?x=%", {}, html_headers }

      it "expect to render the 400 page instead of serving the asset" do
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

    context "when a request with a malformed escape is refused" do
      before do
        stub_and_passthrough(monitor, :instrument)
      end

      it "expect not to report the error to Karafka monitoring" do
        monitor.expects(:instrument).never

        get "dashboard?x=%", {}, html_headers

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
