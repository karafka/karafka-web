# frozen_string_literal: true

# Verifies that a Web UI setup using the former `config.ui.dlq_patterns` name still configures
# the dead letter queue auto-discovery patterns and passes the config validation.

require "bundler/setup"
require "karafka/web"
require "securerandom"

Karafka::Web.setup do |config|
  config.ui.sessions.secret = SecureRandom.hex(64)
  config.ui.dlq_patterns << /legacy_errors/
end

patterns = Karafka::Web.config.ui.dead_letter_queue_patterns

exit(1) unless patterns == [/(dlq)|(dead_letter)/i, /legacy_errors/]

Karafka::Web.setup do |config|
  config.ui.dlq_patterns = [/legacy_only/]
end

exit(1) unless Karafka::Web.config.ui.dead_letter_queue_patterns == [/legacy_only/]
exit(1) unless Karafka::Web.config.to_h[:ui][:dead_letter_queue_patterns] == [/legacy_only/]

Karafka::Web::Contracts::Config.new.validate!(Karafka::Web.config.to_h)

Karafka::Web.config.ui.dlq_patterns = "not-an-array"

error = begin
  Karafka::Web::Contracts::Config.new.validate!(Karafka::Web.config.to_h)
  nil
rescue Karafka::Web::Errors::ContractError => e
  e
end

exit(1) unless error
exit(1) unless error.message.include?("ui.dead_letter_queue_patterns")
