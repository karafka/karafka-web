# frozen_string_literal: true

# Scenarios: limited

require "bundler/setup"
require "karafka/web"

shell = Karafka::Web::Tracking::MemoizedShell.new
container_metrics = Karafka::Web::Tracking::Consumers::Sampler::Metrics::Container.new(shell)

active = Karafka::Web::Tracking::Consumers::Sampler::Metrics::Container.active?

exit(1) unless active

has_v2 = File.exist?("/sys/fs/cgroup/cgroup.controllers")
has_v1 = File.exist?("/sys/fs/cgroup/memory/memory.limit_in_bytes")

exit(1) unless has_v2 || has_v1

memory_limit = Karafka::Web::Tracking::Consumers::Sampler::Metrics::Container.memory_limit

exit(1) unless memory_limit
exit(1) unless memory_limit.between?(514_000, 534_000)

memory_size = container_metrics.memory_size

exit(1) unless memory_size < 600_000
exit(1) unless memory_size > 400_000

memory_usage = container_metrics.memory_usage

exit(1) unless memory_usage > 0
exit(1) unless memory_usage.is_a?(Integer)

cpus = container_metrics.cpus

exit(1) unless cpus > 0
exit(1) unless cpus.is_a?(Integer)

memory_threads_ps = container_metrics.memory_threads_ps

exit(1) unless memory_threads_ps
exit(1) unless memory_threads_ps.is_a?(Array)

memory_total = container_metrics.memory_total_usage(memory_threads_ps)

exit(1) unless memory_total > 0

threads = container_metrics.threads(memory_threads_ps)

exit(1) unless threads > 0
