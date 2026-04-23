require "test_helper"

module Chat
  class ToolCallRunnerTest < ActiveSupport::TestCase
    test "executes ingredient lookup with parsed query" do
      called_with = nil
      result = ToolCallRunner.new(
        {
          messages: [ { "role" => "user", "content" => "Is banana low FODMAP?" } ],
          assistant_message: assistant_tool_call(arguments: { query: "banana" }.to_json)
        },
        lookup_tool: ->(query) {
          called_with = query
          { ingredients: [ { query: "banana", status: "not_found" } ] }
        }
      ).call

      assert_equal "banana", called_with
      assert_equal 1, result.payloads.size
      assert_equal "tool", result.tool_messages.first["role"]
      assert_equal "call_123", result.tool_messages.first["tool_call_id"]
    end

    test "falls back to latest user message when arguments are malformed" do
      called_with = nil
      ToolCallRunner.new(
        {
          messages: [ { "role" => "user", "content" => "Check ingredients: banana and milk" } ],
          assistant_message: assistant_tool_call(arguments: "{not json")
        },
        lookup_tool: ->(query) {
          called_with = query
          { ingredients: [] }
        }
      ).call

      assert_equal "Check ingredients: banana and milk", called_with
    end

    test "ignores unknown tool names" do
      result = ToolCallRunner.new(
        {
          messages: [ { "role" => "user", "content" => "Check banana" } ],
          assistant_message: assistant_tool_call(name: "unknown_lookup", arguments: "{}")
        },
        lookup_tool: ->(*) { flunk "lookup tool should not run" }
      ).call

      assert_empty result.tool_messages
      assert_empty result.payloads
    end

    test "returns tool error messages when lookup execution raises" do
      result = ToolCallRunner.new(
        {
          messages: [ { "role" => "user", "content" => "Check banana" } ],
          assistant_message: assistant_tool_call(arguments: { query: "banana" }.to_json)
        },
        lookup_tool: ->(*) { raise "lookup unavailable" }
      ).call

      assert_empty result.payloads
      assert_equal({ "error" => "lookup unavailable" }, JSON.parse(result.tool_messages.first["content"]))
    end

    private

    def assistant_tool_call(name: "ingredient_lookup", arguments:)
      {
        "role" => "assistant",
        "content" => nil,
        "tool_calls" => [
          {
            "id" => "call_123",
            "type" => "function",
            "function" => {
              "name" => name,
              "arguments" => arguments
            }
          }
        ]
      }
    end
  end
end
