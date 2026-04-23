module Chat
  class AssistantBroadcaster < Service
    def initialize(stream_name:, dom_id:)
      @stream_name = stream_name
      @dom_id = dom_id
    end

    def broadcast(content)
      Turbo::StreamsChannel.broadcast_replace_to(
        @stream_name,
        target: @dom_id,
        partial: "chats/message",
        locals: { role: "assistant", content: content, dom_id: @dom_id }
      )
    end
  end
end
