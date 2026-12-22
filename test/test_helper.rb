# frozen_string_literal: true

$VERBOSE = true

require "simplecov"
require "rack/test"
require "ostruct"
require "cgi/escape"
require "singleton"
require "digest"
require "erb"
require "ripper"
require "warning"

# Enable all opt-in warning categories. Warning.categories is available
# since Ruby 3.4; on older Rubies this is a no-op.
if Warning.respond_to?(:categories)
  (Warning.categories - %i[experimental]).each do |cat|
    Warning[cat] = true
  end
end

Warning.process do |warning|
  next unless warning.include?(Dir.pwd)
  # Allow OpenStruct usage only in tests
  next if warning.include?("OpenStruct use") && warning.include?("/test/")
  next if warning.include?("vendor/")
  next if warning.include?("fixture_file")
  # JRuby reports parse warnings on Tilt's template locals assignments (negative line
  # numbers), which MRI hides, so unused template locals (e.g. icon `size`) warn only there
  next if defined?(JRUBY_VERSION) &&
    warning.include?(".erb:") &&
    warning.include?("assigned but unused variable")
  # Both Roda app classes (OSS and Pro) intentionally accumulate many object shapes because
  # different routes set different subsets of controller response attributes. Controller
  # classes themselves have the same characteristic: most conditionally set a handful of
  # instance variables depending on the specific request branch taken (e.g. Explorer's #show
  # only sets @safe_key/@safe_headers/@safe_payload when the message isn't a compacted/system
  # entry). Which controller happens to be the one that crosses the shape-variation threshold
  # depends on minitest's random run order, which is why this previously surfaced as an
  # intermittent, seemingly-unrelated CI-only failure (e.g. a transactional Explorer spec)
  # instead of a stable, reproducible one. Restructuring controllers to avoid this would be
  # significantly complex across the whole controllers layer, matching the existing Ui::App
  # exception below.
  next if warning.include?("shape variations") &&
    (warning.include?("Ui::App") || warning.include?("Ui::Controllers"))

  raise "Warning in your code: #{warning}"
end

# Are we running regular tests or pro tests
SPECS_TYPE = ENV.fetch("SPECS_TYPE", "default")

# Parallel group ID for unique SimpleCov command names
PARALLEL_GROUP_ID = ENV.fetch("PARALLEL_GROUP_ID", "")

# Don't include unnecessary stuff into rcov
SimpleCov.start do
  skip "/test/"
  skip "/vendor/"
  skip "/gems/"
  skip "/.bundle/"
  skip "/doc/"
  skip "/config/"

  # Use unique command name per parallel group for proper merging
  cmd_name = PARALLEL_GROUP_ID.empty? ? SPECS_TYPE : "#{SPECS_TYPE}-#{PARALLEL_GROUP_ID}"
  command_name cmd_name
  merge_timeout 3600
  enable_coverage :branch

  # When running in parallel, every worker shares the same coverage/ directory. The default
  # HTML formatter writes coverage/coverage.json on exit, so concurrent workers clobber each
  # other's file. Since simplecov 1.1.1 this raises a "concurrent overwrite" warning which our
  # warning-to-error handler escalates into a failure. Each worker only needs to persist its
  # raw .resultset.json (always written regardless of formatter); the human-readable report is
  # produced once by the single collation step in bin/check_coverage. So we drop the file
  # writing formatter for parallel workers and keep it only for non-parallel local runs.
  formatter SimpleCov::Formatter::SimpleFormatter unless PARALLEL_GROUP_ID.empty?
end

# Only check minimum coverage when not running in parallel mode
# Coverage is checked after merging all results in bin/check_coverage
if SPECS_TYPE == "pro" && ENV["PARALLEL"].nil?
  require_relative "support/coverage_config"
  SimpleCov.minimum_coverage(
    line: CoverageConfig::LINE_COVERAGE,
    branch: CoverageConfig::BRANCH_COVERAGE
  )
end

# Load Pro components when running pro specs
if ENV["SPECS_TYPE"] == "pro"
  mod = Module.new do
    class << self
      def token
        ENV.fetch("KARAFKA_PRO_LICENSE_TOKEN")
      end

      def version
        ENV.fetch("KARAFKA_PRO_LICENSE_VERSION")
      end
    end
  end

  Karafka.const_set(:License, mod)
  require "zeitwerk"
  require "karafka/pro/loader"
end

require "karafka/web"

require "minitest/autorun"
require "minitest/spec"
require "mocha/minitest"

Dir["#{File.dirname(__FILE__)}/support/**/*.rb"].each { |f| require f }

# Provide described_class support in Minitest::Spec
# Walks the describe hierarchy to find the class being described
module MinitestDescribedClass
  def described_class
    klass = self.class

    while klass&.respond_to?(:desc)
      return klass.desc if klass.desc.is_a?(Class) || klass.desc.is_a?(Module)

      klass = klass.superclass
    end

    nil
  end
end

# Add context as alias for describe, and include helpers
class Minitest::Spec
  include MinitestDescribedClass
  include Factories
  include TopicsManagerHelper
  include StubHelpers
  include StubConstHelper

  class << self
    alias_method :context, :describe

    # Class-level described_class for use in describe blocks (e.g., include described_class)
    # Walks the describe hierarchy to find the class being described
    def described_class
      klass = self

      while klass.respond_to?(:desc)
        return klass.desc if klass.desc.is_a?(Class) || klass.desc.is_a?(Module)

        klass = klass.superclass
      end

      nil
    end
  end
end

# Base class for controller specs, picked by `describe` for `*::Controllers::*Controller` classes
class ControllerSpec < Minitest::Spec
  include Rack::Test::Methods
  include ControllerHelper
end

Minitest::Spec.register_spec_type(ControllerSpec) do |desc|
  desc.is_a?(Module) && desc.to_s.include?("::Controllers") && desc.to_s.end_with?("Controller")
end

require "karafka/core/helpers/minitest_locator"
extend Karafka::Core::Helpers::MinitestLocator.new(__FILE__)

include TopicsManagerHelper

# We set it here because we fake Web-UI topics and without this the faked once would have
# the default deserializer instead of the Web one. Since we reset routes with each test and
# dynamically "replace" certain web ui topics in particular tests, we need to have the web
# deserializer set always for each test to simplify things. Otherwise we would have to re-draw
# defaults in each test after any of the web-ui topics alterations.
def draw_defaults
  Karafka::App.routes.draw do
    defaults do
      deserializers(
        payload: Karafka::Web::Serialization::Deserializer.new
      )
    end
  end
end

module Karafka
  # Configuration for test env
  class App
    setup do |config|
      config.kafka = { "bootstrap.servers": "127.0.0.1:9092" }
      config.client_id = rand.to_s
    end
  end
end

# Alias for two producers that we need in tests. Regular one that is not transactional and the
# other one that is transactional for transactional tests
PRODUCERS = Struct.new(:regular, :transactional).new(
  Karafka.producer,
  WaterDrop::Producer.new do |p_config|
    p_config.kafka = Karafka::Setup::AttributesMap.producer(Karafka::App.config.kafka.dup)
    p_config.kafka[:"transactional.id"] = SecureRandom.uuid
    p_config.logger = Karafka::App.config.logger
  end
)

# Topics that we will use for all the tests as the primary karafka-web topics for valid cases
TOPICS = Array.new(7) { create_topic }

# Global setup that runs before each test
Minitest::Spec.class_eval do
  before do
    # Prepare clean routing setup for each test
    # We do this because some of the tests extend routing and we do not want them to interfere
    # with each other.
    Karafka::App.routes.clear
    Karafka::Server.workers = Karafka::Processing::WorkersPool.new
    draw_defaults
    Karafka::Web::Management::Actions::Enable.new.send(:extend_routing)

    Karafka::Web.config.tracking.consumers.sampler.clear
    Karafka::Web.config.tracking.producers.sampler.clear

    Karafka::Web.config.ui.cache.clear

    LastUiError.clear

    # Set existing topics
    Karafka::Web.config.topics.consumers.states.name = TOPICS[0]
    Karafka::Web.config.topics.consumers.metrics.name = TOPICS[1]
    Karafka::Web.config.topics.consumers.reports.name = TOPICS[2]
    Karafka::Web.config.topics.consumers.commands.name = TOPICS[3]
    Karafka::Web.config.topics.errors.name = TOPICS[4]
    if SPECS_TYPE == "pro"
      Karafka::Web.config.topics.trails.name = TOPICS[5]
      Karafka::Web.config.topics.settings.name = TOPICS[6]
      Karafka::Web.config.ui.settings.active = false
      Karafka::Web::Pro::Settings::Store.reset
    end

    # Enable all features in case they were disabled for the controllers tests
    if Karafka.pro? && described_class &&
        described_class < Karafka::Web::Ui::Controllers::BaseController
      Karafka::Web.config.commanding.active = true
      Karafka::Web.config.ui.topics.management.active = true
    end

    # They decide which MCP tools are listed and other specs of the same process may change them
    if Karafka.pro? && described_class.to_s.start_with?("Karafka::Web::Pro::Mcp")
      Karafka::Web.config.commanding.active = false
      Karafka::Web.config.ui.topics.management.active = true
    end
  end

  # Restore them as some tests modify those and validate controller responses.
  # IMPORTANT: Minitest::Spec's `after` uses define_method(:teardown), so each call
  # REPLACES the previous one. All after-test logic must be in a single `after` block.
  after do
    breadcrumbs_page = nil

    # Links validation for controller tests (must run before cleanup)
    if respond_to?(:last_response) && respond_to?(:app)
      begin
        resp = last_response
        if failures.none? && resp&.ok? && resp&.content_type&.include?("text/html")
          validator = LinksValidator.instance
          validator.context = self
          validator.description = name
          validator.validate_all!(resp)

          breadcrumbs_page = resp.body
        end
      rescue Rack::Test::Error
        # No request was made in this test, skip validation
      end
    end

    StubHelpers.cleanup!
    StubConstHelper.cleanup!

    Karafka::Web.config.topics.consumers.states.name = TOPICS[0]
    Karafka::Web.config.topics.consumers.metrics.name = TOPICS[1]
    Karafka::Web.config.topics.consumers.reports.name = TOPICS[2]
    Karafka::Web.config.topics.consumers.commands.name = TOPICS[3]
    Karafka::Web.config.topics.errors.name = TOPICS[4]
    if SPECS_TYPE == "pro"
      Karafka::Web.config.topics.trails.name = TOPICS[5]
      Karafka::Web.config.topics.settings.name = TOPICS[6]
      Karafka::Web.config.ui.settings.active = false
      Karafka::Web::Pro::Settings::Store.reset
    end

    # Last, as it fails the spec, which must not skip the cleanup above
    BreadcrumbsValidator.instance.validate!(self, breadcrumbs_page) if breadcrumbs_page
  end
end

Minitest.after_run do
  PRODUCERS.regular.close
  PRODUCERS.transactional.close
end

Karafka::Web.setup do |config|
  config.topics.consumers.states.name = TOPICS[0]
  config.topics.consumers.metrics.name = TOPICS[1]
  config.topics.consumers.reports.name = TOPICS[2]
  config.topics.consumers.commands.name = TOPICS[3]
  config.topics.errors.name = TOPICS[4]
  if SPECS_TYPE == "pro"
    config.topics.trails.name = TOPICS[5]
    config.topics.settings.name = TOPICS[6]
  end

  # Disable so it is not auto-subscribed under the hood of tests
  config.commanding.active = false if Karafka.pro?
end

draw_defaults

produce(TOPICS[0], Fixtures.consumers_states_file)
produce(TOPICS[1], Fixtures.consumers_metrics_file)
produce(TOPICS[2], Fixtures.consumers_reports_file)
produce(TOPICS[3], Fixtures.consumers_commands_file("consumers/current.json"))

# Run the migrations so even if we use older fixtures, the data in Kafka is aligned
Karafka::Web::Management::Actions::MigrateStatesData.new.call

Karafka::Web.enable!

# Wires LastUiError (see test/support/helpers/last_ui_error.rb) into the same error.occurred
# monitor event the production error handler already uses to dispatch Web UI errors, so
# assert_ok can surface the actual exception on a 500 instead of just a generic HTML body dump.
Karafka.monitor.subscribe("error.occurred") do |event|
  LastUiError.errors << event[:error] if event[:type] == "web.ui.error"
end

# Disable CSRF checks for tests
# Must configure on all classes due to Roda's opts inheritance
Karafka::Web::Ui::Base.plugin(:sec_fetch_site_csrf, check_request_methods: [])
Karafka::Web::Ui::App.plugin(:sec_fetch_site_csrf, check_request_methods: [])
Karafka::Web::Pro::Ui::App.plugin(:sec_fetch_site_csrf, check_request_methods: []) if Karafka.pro?

# Stash CLI args for Minitest before clearing ARGV
# (Karafka CLI tests would otherwise report invalid options)
# We need to clear argv because otherwise we would get reports on invalid options for CLI tests
minitest_args = ARGV.dup
ARGV.clear

Minitest.singleton_class.prepend(
  Module.new do
    define_method(:run) do |args = []|
      super(minitest_args)
    end
  end
)
