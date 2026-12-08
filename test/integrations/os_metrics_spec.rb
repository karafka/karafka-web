# frozen_string_literal: true

# Scenarios: limited, unlimited, strict, jruby

require "bundler/setup"
require "karafka/web"

shell = Karafka::Web::Tracking::MemoizedShell.new
os_metrics = Karafka::Web::Tracking::Consumers::Sampler::Metrics::Os.new(shell)

memory_size = os_metrics.memory_size

exit(1) unless memory_size > 0
exit(1) unless memory_size.is_a?(Integer)

memory_usage = os_metrics.memory_usage

exit(1) unless memory_usage > 0
exit(1) unless memory_usage.is_a?(Integer)
exit(1) unless memory_usage < memory_size

cpus = os_metrics.cpus

exit(1) unless cpus > 0
exit(1) unless cpus.is_a?(Integer)

cpu_usage = os_metrics.cpu_usage

exit(1) unless cpu_usage.is_a?(Array)
exit(1) unless cpu_usage.length == 3
cpu_usage.each_with_index do |load, i|
  exit(1) unless load.is_a?(Float)
  exit(1) unless load >= 0
end

memory_usage_before = os_metrics.memory_usage
memory_threads_ps = os_metrics.memory_threads_ps
memory_usage_after = os_metrics.memory_usage

if memory_threads_ps
  exit(1) unless memory_threads_ps.is_a?(Array)
  exit(1) unless memory_threads_ps.any?
  sample = memory_threads_ps.first

  exit(1) unless sample.is_a?(Array)
  exit(1) unless sample.length == 3

  memory_total = os_metrics.memory_total_usage(memory_threads_ps)

  exit(1) unless memory_total > 0
  exit(1) unless memory_total.is_a?(Integer)

  current_process = memory_threads_ps.find { |row| row.last == Process.pid }

  exit(1) unless current_process
  exit(1) unless current_process.first > 0

  # statm and VmRSS cannot be read at the same moment and RSS moves between reads (JRuby GC)
  min_rss, max_rss = [memory_usage_before, memory_usage_after].minmax
  min_rss = (min_rss * 0.9).floor
  max_rss = (max_rss * 1.1).ceil

  exit(1) unless current_process.first.between?(min_rss, max_rss)

  threads = os_metrics.threads(memory_threads_ps)

  exit(1) unless threads >= 0
  exit(1) unless threads.is_a?(Integer)
end
