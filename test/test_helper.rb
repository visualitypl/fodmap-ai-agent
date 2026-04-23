ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # Add more helper methods to be used by all tests here...
    def stub_singleton_method(object, method_name, replacement = nil, &block)
      implementation = replacement.nil? ? block : replacement
      singleton_class = class << object
        self
      end
      original_method = :"__codex_original_#{method_name}_#{SecureRandom.hex(4)}"

      singleton_class.alias_method original_method, method_name
      singleton_class.define_method(method_name) do |*args, **kwargs, &method_block|
        if implementation.respond_to?(:call)
          implementation.call(*args, **kwargs, &method_block)
        else
          implementation
        end
      end

      yield
    ensure
      singleton_class.alias_method method_name, original_method
      singleton_class.remove_method original_method
    end
  end
end
