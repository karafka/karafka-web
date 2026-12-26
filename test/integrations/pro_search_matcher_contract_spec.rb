# frozen_string_literal: true

# Verifies that booting with an Explorer search matcher that is not a class fails the Web UI
# setup with the "must be a class" search config validation error instead of a NoMethodError,
# so the reported error names the matcher config as the problem.
#
# Needs a Pro license in `KARAFKA_PRO_LICENSE_TOKEN`. Without a license it exits 0 unrun,
# because Pro cannot load without one.

require "bundler/setup"
require "securerandom"

if ENV["KARAFKA_PRO_LICENSE_TOKEN"].to_s.empty?
  exit 0
end

module Karafka
  License = Module.new do
    class << self
      def token
        ENV.fetch("KARAFKA_PRO_LICENSE_TOKEN")
      end

      # Karafka needs both methods but verifies only the token, so a fallback covers environments
      # that set no version
      def version
        ENV.fetch("KARAFKA_PRO_LICENSE_VERSION", "0")
      end
    end
  end
end

require "karafka"
require "karafka/web"
require_relative "helper"

include IntegrationHelper

class KarafkaApp < Karafka::App
  setup do |config|
    config.kafka = { "bootstrap.servers": ENV.fetch("KAFKA_BOOTSTRAP_SERVERS", "127.0.0.1:9092") }
    config.client_id = "it-pro-search-matcher-#{SecureRandom.hex(6)}"
  end
end

Karafka::Web.setup do |config|
  config.ui.sessions.secret = SecureRandom.hex(64)
end

Karafka::Web.config.ui.search.matchers = [Struct.new(:name).new("struct_matcher")]

error = begin
  Karafka::Web::Pro::Loader.post_setup_all(Karafka::Web.config)
  nil
rescue => e
  e
end

assert_kind_of(
  Karafka::Errors::InvalidConfigurationError,
  error,
  "A non-class search matcher should fail the boot validation with a config error"
)

named = error.message.include?("ui.search.matchers")

assert(named, "The validation error should name the search matchers config")

class_message = error.message.include?("must be a class")

assert(class_message, "The validation error should report that the matcher must be a class")
