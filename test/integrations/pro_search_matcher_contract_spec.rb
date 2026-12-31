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

# Verifies that a Web UI setup with an Explorer search matcher that is not a class fails
# with the "must be a class" search config validation error instead of a NoMethodError,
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

error = begin
  Karafka::Web.setup do |config|
    config.ui.sessions.secret = SecureRandom.hex(64)
    config.ui.search.matchers = [Struct.new(:name).new("struct_matcher")]
  end
  nil
rescue => e
  e
end

assert_kind_of(
  Karafka::Errors::InvalidConfigurationError,
  error,
  "A non-class search matcher should fail the Web UI setup with a config error"
)

named = error.message.include?("ui.search.matchers")

assert(named, "The validation error should name the search matchers config")

class_message = error.message.include?("must be a class")

assert(class_message, "The validation error should report that the matcher must be a class")
