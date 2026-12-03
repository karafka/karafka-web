# frozen_string_literal: true

# Helpers for common Mocha stubbing patterns
module StubHelpers
  # Registry of passthrough stubs for cleanup
  PASSTHROUGH_REGISTRY = []

  # Stubs a method while preserving the original implementation.
  # Useful when you need to spy on calls to a method without changing its behavior, or to
  # return fixed results for some arguments only.
  #
  # @param obj [Object] object whose method we stub
  # @param method_name [Symbol] name of the method
  # @param overrides [Hash{Array => Object}] results returned for given positional arguments
  #   instead of calling the original. Use it rather than Mocha `.with` stubs on top of this
  #   passthrough: Mocha raises on calls with any other arguments instead of passing them through
  def stub_and_passthrough(obj, method_name, overrides = {})
    original = obj.method(method_name)
    is_singleton = obj.singleton_methods.include?(method_name.to_sym)
    original_for_restore = is_singleton ? obj.method(method_name) : nil

    if obj.singleton_methods(false).include?(method_name.to_sym)
      obj.singleton_class.remove_method(method_name)
    end

    obj.define_singleton_method(method_name) do |*args, **kwargs, &blk|
      next overrides[args] if overrides.key?(args)

      original.call(*args, **kwargs, &blk)
    end

    PASSTHROUGH_REGISTRY << [obj, method_name, original_for_restore, is_singleton]
  end

  class << self
    # Clean up passthrough stubs
    def cleanup!
      PASSTHROUGH_REGISTRY.each do |obj, method_name, original_for_restore, is_singleton|
        begin
          obj.singleton_class.remove_method(method_name)
        rescue NameError
          nil
        end

        begin
          if is_singleton && original_for_restore
            obj.define_singleton_method(method_name, original_for_restore)
          end
        rescue
          nil
        end
      end
      PASSTHROUGH_REGISTRY.clear
    end
  end
end
