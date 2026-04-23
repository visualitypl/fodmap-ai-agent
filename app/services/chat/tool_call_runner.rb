require "json"

module Chat
  class ToolCallRunner < Service
    Result = Data.define(:tool_messages, :payloads)

    def initialize(attributes = {}, lookup_tool: Fodmap::IngredientLookupTool)
      @messages = attributes.fetch(:messages)
      @assistant_message = attributes.fetch(:assistant_message)
      @lookup_tool = lookup_tool
    end

    def call
      tool_messages = []
      payloads = []

      Array(@assistant_message["tool_calls"]).each do |tool_call|
        function = tool_call["function"] || {}
        unless function["name"] == "ingredient_lookup"
          Rails.logger.warn("Ignoring unknown tool call: #{function["name"].inspect}")
          next
        end

        begin
          query = tool_query(function["arguments"], latest_user_content(@messages))
          payload = @lookup_tool.call(query)
          payloads << payload
          tool_messages << tool_message(tool_call, payload.to_json)
        rescue => e
          Rails.logger.warn("ingredient_lookup tool failed: #{e.class}: #{e.message}")
          tool_messages << tool_message(tool_call, { error: e.message }.to_json)
        end
      end

      Result.new(tool_messages: tool_messages, payloads: payloads)
    end

    private

    def tool_query(arguments, fallback)
      parsed = JSON.parse(arguments.to_s)
      query = parsed["query"].to_s.strip
      query.presence || fallback
    rescue JSON::ParserError
      Rails.logger.warn("ingredient_lookup tool returned malformed arguments: #{arguments.inspect}")
      fallback
    end

    def tool_message(tool_call, content)
      {
        "role" => "tool",
        "tool_call_id" => tool_call["id"],
        "name" => "ingredient_lookup",
        "content" => content
      }
    end

    def latest_user_content(messages)
      messages.reverse.find { |message| message["role"] == "user" }&.fetch("content", "").to_s
    end
  end
end
