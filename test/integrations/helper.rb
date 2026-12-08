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

  # Asserts that a collection or a string includes an item, exits with error if not
  #
  # @param collection [#include?] the collection or string to check
  # @param item [Object] the expected item
  # @param message [String] error message to display if assertion fails
  def assert_includes(collection, item, message)
    return if collection.include?(item)

    puts <<~ERROR
      FAILED: #{message}
        Expected to include: #{item}
        Got: #{collection}
    ERROR
    exit 1
  end

  # Asserts that a collection or a string does not include an item, exits with error if it does
  #
  # @param collection [#include?] the collection or string to check
  # @param item [Object] the item that must not be included
  # @param message [String] error message to display if assertion fails
  def refute_includes(collection, item, message)
    return unless collection.include?(item)

    puts <<~ERROR
      FAILED: #{message}
        Expected not to include: #{item}
        Got: #{collection}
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
