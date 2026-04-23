module Chat
  class SubmitMessage < Service
    Result = Data.define(:chat_id, :messages, :stream_name, :user_dom_id, :assistant_dom_id) do
      def turbo_streams(view_context)
        [
          view_context.turbo_stream.remove("starter-prompts"),
          view_context.turbo_stream.append(
            "messages",
            partial: "chats/message",
            locals: { role: "user", content: latest_user_content, dom_id: user_dom_id }
          ),
          view_context.turbo_stream.append(
            "messages",
            partial: "chats/message",
            locals: { role: "assistant", content: "", dom_id: assistant_dom_id }
          ),
          view_context.turbo_stream.replace("chat-form", partial: "chats/form")
        ]
      end

      private

      def latest_user_content
        messages.reverse.find { |message| message["role"] == "user" }&.fetch("content", "").to_s
      end
    end

    def initialize(attributes = {}, message_store: MessageStore.new, id_generator: -> { SecureRandom.hex(4) })
      @chat_id = attributes.fetch(:chat_id)
      @user_content = attributes.fetch(:user_content)
      @message_store = message_store
      @id_generator = id_generator
    end

    def call
      messages = @message_store.append(@chat_id, { "role" => "user", "content" => @user_content })

      Result.new(
        chat_id: @chat_id,
        messages: messages,
        stream_name: "chat:#{@chat_id}",
        user_dom_id: "msg-#{@id_generator.call}",
        assistant_dom_id: "msg-#{@id_generator.call}"
      )
    end
  end
end
