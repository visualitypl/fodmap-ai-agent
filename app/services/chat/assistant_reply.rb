module Chat
  class AssistantReply < Service
    REFUSAL_MESSAGE = "Sorry, I can only help with food-related questions — ingredients, recipes, nutrition, FODMAP, and similar. Try asking me something about food."
    RESPONSE_SYSTEM_PROMPT = <<~PROMPT.squish
      You are a helpful food and nutrition assistant. Keep general educational answers concise but complete, usually 2 short paragraphs or 3 to 5 brief bullets. For simple definitions such as "what is FODMAP?", answer in about 80 to 120 words. Avoid long sectioned explanations unless the user asks for detail.
    PROMPT
    LOOKUP_SUMMARY_SYSTEM_PROMPT = <<~PROMPT.squish
      You are summarizing FODMAP ingredient lookup results for a user.
      Meaning fructose_g, glucose_g fructan_g, lactose_g, gos_g , polyol_g are carbohydrates relevant to FODMAP dietary restrictions.
      Use only the raw tool data provided in the tool messages. Write a clear, natural summary instead of exposing JSON or Ruby field names. Mention when an ingredient is matched, ambiguous, or not found. Preserve uncertainty from match_type, score, and candidates. Treat missing values as unknown, not zero. Do not invent serving thresholds, medical advice, or nutrition claims that are not present in the tool data.
    PROMPT

    Result = Data.define(:mode, :content, :messages)

    def initialize(
      attributes = {},
      lm_client: LmStudio::Client.new,
      domain_classifier: FoodDomainClassifier,
      tool_runner: ToolCallRunner
    )
      @messages = attributes.fetch(:messages)
      @lm_client = lm_client
      @domain_classifier = domain_classifier
      @tool_runner = tool_runner
    end

    def call
      messages = @messages
      user_content = latest_user_content(messages)
      return Result.new(mode: :static, content: REFUSAL_MESSAGE, messages: nil) unless @domain_classifier.call(user_content)

      conversation_messages = response_messages(messages)
      assistant_message = @lm_client.complete(
        conversation_messages,
        tools: ToolDefinitions.all,
        tool_choice: "auto"
      )

      tool_calls = Array(assistant_message["tool_calls"])
      if tool_calls.empty?
        content = assistant_message["content"].to_s
        return Result.new(mode: :static, content: content, messages: nil) if content.present?

        return Result.new(mode: :stream, content: nil, messages: conversation_messages)
      end

      tool_result = @tool_runner.call(messages: messages, assistant_message: assistant_message)
      if tool_result.tool_messages.empty?
        content = assistant_message["content"].to_s
        return Result.new(mode: :static, content: content, messages: nil) if content.present?

        return Result.new(mode: :stream, content: nil, messages: conversation_messages)
      end

      Result.new(
        mode: :stream,
        content: nil,
        messages: lookup_summary_messages(messages, assistant_message, tool_result.tool_messages)
      )
    end

    private

    def response_messages(messages)
      [
        { "role" => "system", "content" => RESPONSE_SYSTEM_PROMPT },
        *messages
      ]
    end

    def lookup_summary_messages(messages, assistant_message, tool_messages)
      [
        { "role" => "system", "content" => LOOKUP_SUMMARY_SYSTEM_PROMPT },
        *messages,
        assistant_message,
        *tool_messages
      ]
    end

    def latest_user_content(messages)
      messages.reverse.find { |message| message["role"] == "user" }&.fetch("content", "").to_s
    end
  end
end
