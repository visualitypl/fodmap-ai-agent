require "test_helper"

module Chat
  class AssistantReplyTest < ActiveSupport::TestCase
    test "refuses non-food requests" do
      reply = AssistantReply.new(
        { messages: [ { "role" => "user", "content" => "what's the weather?" } ] },
        domain_classifier: ->(*) { false }
      ).call

      assert_equal :static, reply.mode
      assert_equal AssistantReply::REFUSAL_MESSAGE, reply.content
    end

    test "returns normal assistant content when model does not call a tool" do
      lm_client = fake_lm_client({ "role" => "assistant", "content" => "Try rice with eggs and sauteed carrots." })
      messages = [ { "role" => "user", "content" => "Tell me a dinner idea with rice." } ]

      reply = AssistantReply.new(
        { messages: messages },
        lm_client: lm_client,
        domain_classifier: ->(*) { true },
        tool_runner: ->(*) { flunk "lookup tool should not run" }
      ).call

      assert_equal :static, reply.mode
      assert_equal "Try rice with eggs and sauteed carrots.", reply.content
      assert_equal "system", lm_client.messages.first["role"]
      assert_includes lm_client.messages.first["content"], "80 to 120 words"
      assert_equal messages, lm_client.messages.drop(1)
    end

    test "streams lookup payloads to assistant with summarization system prompt" do
      assistant_message = assistant_tool_call(arguments: { query: "banana and milk" }.to_json)
      payload = {
        ingredients: [
          {
            query: "banana",
            status: "matched",
            match_type: "exact",
            matched_name: "Banana",
            categories: [ "Fructose" ],
            glucose_g: "4.400",
            fructose_g: "2.600",
            total_fodmap_g: "0.500"
          }
        ]
      }
      tool_message = { "role" => "tool", "tool_call_id" => "call_123", "name" => "ingredient_lookup", "content" => payload.to_json }

      reply = AssistantReply.new(
        { messages: [ { "role" => "user", "content" => "Is banana and milk low FODMAP?" } ] },
        lm_client: fake_lm_client(assistant_message),
        domain_classifier: ->(*) { true },
        tool_runner: ->(*) { ToolCallRunner::Result.new(tool_messages: [ tool_message ], payloads: [ payload ]) }
      ).call

      assert_equal :stream, reply.mode
      assert_nil reply.content
      assert_equal "system", reply.messages.first["role"]
      assert_includes reply.messages.first["content"], "Use only the raw tool data"
      assert_equal "assistant", reply.messages.third["role"]
      assert_equal "tool", reply.messages.fourth["role"]
      assert_equal payload.deep_stringify_keys, JSON.parse(reply.messages.fourth["content"])
    end

    test "falls back to streaming when model returns no content and no tool calls" do
      messages = [ { "role" => "user", "content" => "Check banana" } ]

      reply = AssistantReply.new(
        { messages: messages },
        lm_client: fake_lm_client({ "role" => "assistant", "content" => nil }),
        domain_classifier: ->(*) { true }
      ).call

      assert_equal :stream, reply.mode
      assert_nil reply.content
      assert_equal "system", reply.messages.first["role"]
      assert_includes reply.messages.first["content"], "concise but complete"
      assert_equal messages, reply.messages.drop(1)
    end

    test "falls back to streaming with tool messages when lookup returns no ingredients" do
      messages = [ { "role" => "user", "content" => "Check ingredients: banana and milk" } ]
      assistant_message = assistant_tool_call(arguments: { query: "banana and milk" }.to_json)
      tool_message = { "role" => "tool", "content" => { ingredients: [] }.to_json }

      reply = AssistantReply.new(
        { messages: messages },
        lm_client: fake_lm_client(assistant_message),
        domain_classifier: ->(*) { true },
        tool_runner: ->(*) { ToolCallRunner::Result.new(tool_messages: [ tool_message ], payloads: [ { ingredients: [] } ]) }
      ).call

      assert_equal :stream, reply.mode
      assert_nil reply.content
      assert_equal "system", reply.messages.first["role"]
      assert_equal "assistant", reply.messages.third["role"]
      assert_equal "tool", reply.messages.fourth["role"]
    end

    private

    def fake_lm_client(message)
      Class.new do
        attr_reader :messages

        define_method(:initialize) do |message|
          @message = message
        end

        define_method(:complete) do |messages, **|
          @messages = messages
          @message
        end
      end.new(message)
    end

    def assistant_tool_call(arguments:)
      {
        "role" => "assistant",
        "content" => nil,
        "tool_calls" => [
          {
            "id" => "call_123",
            "type" => "function",
            "function" => {
              "name" => "ingredient_lookup",
              "arguments" => arguments
            }
          }
        ]
      }
    end
  end
end
