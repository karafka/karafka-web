# frozen_string_literal: true

require "bundler/setup"
require "karafka/web"

shell = Karafka::Web::Tracking::MemoizedShell.new
container_metrics = Karafka::Web::Tracking::Consumers::Sampler::Metrics::Container.new(shell)

active = Karafka::Web::Tracking::Consumers::Sampler::Metrics::Container.active?

exit(1) unless active

memory_limit = Karafka::Web::Tracking::Consumers::Sampler::Metrics::Container.memory_limit
if !memory_limit.nil? && memory_limit < 100_000_000

  exit 1
end

memory_size = container_metrics.memory_size

exit(1) unless memory_size > 2_000_000

memory_usage = container_metrics.memory_usage

exit(1) unless memory_usage > 0

cpus = container_metrics.cpus

exit(1) unless cpus > 0
