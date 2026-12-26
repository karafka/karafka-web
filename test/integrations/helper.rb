# frozen_string_literal: true

# Common helper methods for integration tests
# Provides assertion utilities for plain Ruby test scripts
module IntegrationHelper
  # Asserts that a condition is true, exits with error if false
  #
  # @param condition [Boolean] the condition to check
  # @param message [String] error message to display if assertion fails
  def assert(condition, message)
    return if condition

    puts "FAILED: #{message}"
    exit 1
  end

  # Asserts that two values are equal, exits with error if not
  #
  # @param expected [Object] the expected value
  # @param actual [Object] the actual value
  # @param message [String] error message to display if assertion fails
  def assert_equal(expected, actual, message)
    return if expected == actual

    puts <<~ERROR
      FAILED: #{message}
        Expected: #{expected}
        Got: #{actual}
    ERROR
    exit 1
  end

  # Asserts that a value is of a specific type, exits with error if not
  #
  # @param value [Object] the value to check
  # @param type [Class] the expected type
  # @param message [String] error message to display if assertion fails
  def assert_type(value, type, message)
    return if value.is_a?(type)

    puts <<~ERROR
      FAILED: #{message}
        Expected type: #{type}
        Got: #{value.class}
    ERROR
    exit 1
  end

  # Asserts that a value is an instance of a class or its subclass
  #
  # @param klass [Class] the expected class
  # @param object [Object] the object to check
  # @param message [String] error message to display if assertion fails
  def assert_kind_of(klass, object, message)
    return if object.is_a?(klass)

    puts <<~ERROR
      FAILED: #{message}
        Expected kind of: #{klass}
        Got: #{object.class}
    ERROR
    exit 1
  end

  # Summarises each Status page check with its alert type, so a failing assertion can show how
  # every check ended
  #
  # @param body [String] the rendered Status page body
  # @return [String] one line per check: "<title>: <alert type>"
  def status_checks(body)
    body.scan(%r{class="alert(?:-box)? alert(?:-box)?-(\w+)".*?<span>\s*(.*?)\s*</span>}m)
      .map { |type, title| "#{title}: #{type}" }
      .join("\n")
  end

  # Starts the Karafka server in a separate process with its output in the given file
  #
  # @param log [String] path to the file where the server output goes
  # @return [Integer] pid of the spawned server
  def start_server(log)
    Process.spawn("bundle", "exec", "karafka", "server", out: log, err: log)
  end

  # Stops a server started with `start_server` and waits for it to exit
  #
  # @param pid [Integer] pid of the spawned server
  def stop_server(pid)
    Process.kill("TERM", pid)
    Process.wait(pid)
  end

  # Waits until the given condition becomes true, failing the scenario when it does not happen
  # in time
  #
  # @param description [String] what we are waiting for, used in the failure message
  # @param timeout [Integer] number of seconds to wait before failing
  def wait_for(description, timeout: 120)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + timeout

    loop do
      break if yield

      if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        assert(false, "Timed out waiting for #{description}")
      end

      sleep(0.5)
    end
  end

  # Asserts that a value is within a range, exits with error if not
  #
  # @param value [Numeric] the value to check
  # @param min [Numeric] minimum value (inclusive)
  # @param max [Numeric] maximum value (inclusive)
  # @param message [String] error message to display if assertion fails
  def assert_in_range(value, min, max, message)
    return if value.between?(min, max)

    puts <<~ERROR
      FAILED: #{message}
        Expected: between #{min} and #{max}
        Got: #{value}
    ERROR
    exit 1
  end
end
