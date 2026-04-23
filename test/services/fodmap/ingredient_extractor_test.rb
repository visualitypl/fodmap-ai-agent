require "test_helper"

module Fodmap
  class IngredientExtractorTest < ActiveSupport::TestCase
    test "returns normalized ingredient arrays from json responses" do
      response = FakeSuccessResponse.new(
        {
          choices: [
            {
              message: {
                content: "{\"ingredients\":[\"Banana\",\"Milk\",\"Garlic Powder\"]}"
              }
            }
          ]
        }.to_json
      )

      stub_singleton_method(Net::HTTP, :new, FakeHttp.new(response)) do
        ingredients = IngredientExtractor.call("Is banana, milk and garlic powder low FODMAP?")

        assert_equal [ "banana", "milk", "garlic powder" ], ingredients
      end
    end

    test "returns empty array on malformed json responses" do
      response = FakeSuccessResponse.new(
        {
          choices: [
            {
              message: {
                content: "banana, milk, honey"
              }
            }
          ]
        }.to_json
      )

      stub_singleton_method(Net::HTTP, :new, FakeHttp.new(response)) do
        assert_equal [], IngredientExtractor.call("banana, milk and honey")
      end
    end

    private

    class FakeHttp
      def initialize(response)
        @response = response
      end

      attr_accessor :read_timeout

      def request(_request)
        @response
      end
    end

    class FakeSuccessResponse
      attr_reader :body

      def initialize(body)
        @body = body
      end

      def code
        "200"
      end

      def is_a?(klass)
        klass == Net::HTTPSuccess || super
      end
    end
  end
end
