module Chat
  class AssistantResponseJob < ApplicationJob
    queue_as :default

    def perform(chat_id:, stream_name:, messages:, assistant_dom_id:)
      buffer = +""
      broadcaster = AssistantBroadcaster.new(stream_name: stream_name, dom_id: assistant_dom_id)

      begin
        reply = AssistantReply.call(messages: messages)

        if reply.mode == :static
          buffer = reply.content.to_s
          broadcaster.broadcast(buffer)
          return
        end

        LmStudio::Client.new.stream(reply.messages || messages) do |delta|
          buffer << delta
          broadcaster.broadcast(buffer)
        end
      rescue => e
        buffer = "[error: #{e.message}]"
        broadcaster.broadcast(buffer)
      ensure
        MessageStore.append(chat_id, { "role" => "assistant", "content" => buffer })
      end
    end
  end
end
