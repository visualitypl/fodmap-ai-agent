require "test_helper"

module LmStudio
  class ClientTest < ActiveSupport::TestCase
    test "builds complete request bodies with optional tools" do
      http = FakeHttp.new(success_response({ choices: [ { message: { role: "assistant", content: "Hi" } } ] }.to_json))
      messages = [ { "role" => "user", "content" => "Check banana" } ]
      tools = [ { type: "function", function: { name: "ingredient_lookup" } } ]

      result = Client.new(http_factory: ->(*) { http }).complete(messages, tools: tools, tool_choice: "auto")

      assert_equal({ "role" => "assistant", "content" => "Hi" }, result)
      body = JSON.parse(http.last_request.body)
      assert_equal messages, body["messages"]
      assert_equal false, body["stream"]
      assert_equal tools.as_json, body["tools"]
      assert_equal "auto", body["tool_choice"]
    end

    test "parses streaming chunks and skips malformed chunks" do
      chunks = [
        "data: {\"choices\":[{\"delta\":{\"content\":\"Hel\"}}]}\n",
        "data: {not json}\n",
        "data: {\"choices\":[{\"delta\":{\"content\":\"lo\"}}]}\n",
        "data: [DONE]\n"
      ]
      http = FakeHttp.new(streaming_response(chunks))
      deltas = []

      Client.new(http_factory: ->(*) { http }).stream([ { "role" => "user", "content" => "Hi" } ]) do |delta|
        deltas << delta
      end

      assert_equal [ "Hel", "lo" ], deltas
      assert_equal true, JSON.parse(http.last_request.body)["stream"]
    end

    test "raises on non-success responses" do
      http = FakeHttp.new(Net::HTTPInternalServerError.new("1.1", "500", "Server Error"))

      error = assert_raises(RuntimeError) do
        Client.new(http_factory: ->(*) { http }).complete([ { "role" => "user", "content" => "Hi" } ])
      end

      assert_equal "LM Studio returned 500", error.message
    end

    private

    class FakeHttp
      attr_accessor :read_timeout
      attr_reader :last_request

      def initialize(response)
        @response = response
      end

      def request(request)
        @last_request = request
        return yield @response if block_given?

        @response
      end
    end

    def success_response(body)
      Net::HTTPOK.new("1.1", "200", "OK").tap do |response|
        response.instance_variable_set(:@body, body)
        response.instance_variable_set(:@read, true)
      end
    end

    def streaming_response(chunks)
      success_response("").tap do |response|
        response.define_singleton_method(:read_body) do |&block|
          chunks.each(&block)
        end
      end
    end
  end
end
