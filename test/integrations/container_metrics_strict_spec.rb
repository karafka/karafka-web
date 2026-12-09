# frozen_string_literal: true

# Scenarios: strict

require "bundler/setup"
require "karafka/web"

shell = Karafka::Web::Tracking::MemoizedShell.new
container_metrics = Karafka::Web::Tracking::Consumers::Sampler::Metrics::Container.new(shell)

memory_limit = Karafka::Web::Tracking::Consumers::Sampler::Metrics::Container.memory_limit

exit(1) unless memory_limit
exit(1) unless memory_limit.between?(252_000, 272_000)

memory_size = container_metrics.memory_size

exit(1) unless memory_size < 300_000
exit(1) unless memory_size > 200_000

memory_usage = container_metrics.memory_usage

exit(1) unless memory_usage > 0

cpus = container_metrics.cpus

exit(1) unless cpus > 0
