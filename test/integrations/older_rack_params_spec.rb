# frozen_string_literal: true

# Verifies the Web UI error pages on Rack versions older than 3.1, where `Rack::BadRequest` does
# not exist. There the params check must still turn query and body input that Rack cannot parse
# into a 400 page, while every other error page (402, 403, 404 and the reported 500) keeps working.
#
# Needs access to rubygems.org. Runs without Kafka and without a Pro license.

require "bundler/setup"
require "open3"
require "securerandom"
require "tmpdir"

CHILD = <<~'RUBY'
  require "karafka/web"
  require "rack/mock"
  require "securerandom"
  require "stringio"

  expected = ENV.fetch("EXPECTED_RACK")
  abort("rack #{Rack.release} is not #{expected}.x") unless Rack.release.start_with?("#{expected}.")
  abort("Rack::BadRequest unexpectedly defined") if defined?(::Rack::BadRequest)

  Karafka::Web.setup do |config|
    config.ui.sessions.secret = SecureRandom.hex(64)
  end

  errors = 0
  Karafka.monitor.subscribe("error.occurred") { errors += 1 }

  def fetch(path, env = {})
    status, _headers, body = Karafka::Web::Ui::App.call(Rack::MockRequest.env_for(path, env))
    body.close if body.respond_to?(:close)
    status
  end

  def post_raw(content_type, body, length = body.bytesize)
    fetch(
      "/no-such-page",
      "REQUEST_METHOD" => "POST",
      "CONTENT_TYPE" => content_type,
      "rack.input" => StringIO.new(body),
      "CONTENT_LENGTH" => length.to_s,
      "HTTP_SEC_FETCH_SITE" => "same-origin"
    )
  end

  # Input Rack cannot parse must render the 400 page on every Rack version the gem allows.
  abort("root malformed escape") unless fetch("/", "QUERY_STRING" => "x=%") == 400
  abort("unknown path malformed escape") unless fetch("/no-such-page", "QUERY_STRING" => "x=%") == 400
  abort("type conflict") unless fetch("/dashboard", "QUERY_STRING" => "a=1&a[b]=2") == 400
  abort("too deep nesting") unless fetch("/dashboard", "QUERY_STRING" => "a#{'[b]' * 120}=1") == 400

  boundary = "----OldRackBoundary"
  truncated = "--#{boundary}\r\nContent-Disposition: form-data; name=\"a\"\r\n\r\nvalue"
  truncated_length = truncated.bytesize + 500
  abort("truncated multipart") unless post_raw("multipart/form-data; boundary=#{boundary}", truncated, truncated_length) == 400

  two_parts = "--#{boundary}\r\nContent-Disposition: form-data; name=\"a\"\r\n\r\n1\r\n" \
    "--#{boundary}\r\nContent-Disposition: form-data; name=\"b\"\r\n\r\n2\r\n--#{boundary}--\r\n"
  Rack::Utils.multipart_total_part_limit = 1
  abort("total part limit") unless post_raw("multipart/form-data; boundary=#{boundary}", two_parts) == 400
  Rack::Utils.multipart_total_part_limit = 1_546

  two_files = "--#{boundary}\r\nContent-Disposition: form-data; name=\"f1\"; filename=\"x\"\r\n" \
    "Content-Type: text/plain\r\n\r\na\r\n" \
    "--#{boundary}\r\nContent-Disposition: form-data; name=\"f2\"; filename=\"y\"\r\n" \
    "Content-Type: text/plain\r\n\r\nb\r\n--#{boundary}--\r\n"
  Rack::Utils.multipart_file_limit = 1
  abort("file limit") unless post_raw("multipart/form-data; boundary=#{boundary}", two_files) == 400
  Rack::Utils.multipart_file_limit = 20

  if expected == "3.0"
    long = "Z" * 71
    long_body = "--#{long}\r\nContent-Disposition: form-data; name=\"a\"\r\n\r\nv\r\n--#{long}--\r\n"
    abort("boundary too long") unless post_raw("multipart/form-data; boundary=#{long}", long_body) == 400
  end

  # Every other error page must keep working where Rack::BadRequest is missing.
  abort("cross-site POST") unless fetch("/support", "REQUEST_METHOD" => "POST", "HTTP_SEC_FETCH_SITE" => "cross-site") == 403
  abort("pro only") unless fetch("/topics") == 402
  abort("not found") unless fetch("/no-such-page") == 404
  abort("support") unless fetch("/support") == 200

  # A controller error must still be a reported 500, not a swallowed 400.
  Karafka::Web::Ui::Controllers::SupportController.class_eval do
    def show
      raise Karafka::Web::Errors::Ui::NotFoundError
    end
  end
  abort("controller not found") unless fetch("/support") == 404

  Karafka::Web::Ui::Controllers::SupportController.class_eval do
    def show
      raise EOFError
    end
  end
  before = errors
  abort("controller EOFError not 500") unless fetch("/support") == 500
  abort("controller EOFError not reported") unless errors == before + 1
RUBY

[
  ["2.2", "~> 2.2.0"],
  ["3.0", "~> 3.0.0"]
].each do |rack_prefix, rack_requirement|
  dir = Dir.mktmpdir
  gemfile = File.join(dir, "Gemfile")
  child = File.join(dir, "child.rb")

  File.write(gemfile, <<~RUBY)
    source "https://rubygems.org"

    gem "rack", "#{rack_requirement}"
    gem "karafka-web", path: "#{File.expand_path("../..", __dir__)}"
  RUBY

  File.write(child, CHILD)

  env = { "BUNDLE_GEMFILE" => gemfile, "EXPECTED_RACK" => rack_prefix }

  Bundler.with_unbundled_env do
    _, status = Open3.capture2e(env, "bundle", "install")
    unless status.success?
      warn("bundle install failed for Rack #{rack_requirement}")
      exit(1)
    end

    out, status = Open3.capture2e(env, "bundle", "exec", "ruby", child)
    unless status.success?
      warn("Rack #{rack_prefix}: #{out.lines.map(&:strip).reject(&:empty?).last}")
      exit(1)
    end
  end
end
