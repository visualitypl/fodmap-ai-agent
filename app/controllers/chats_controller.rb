class ChatsController < ApplicationController
  MAX_MESSAGE_LENGTH = 200
  MESSAGE_TOO_LONG_RESPONSE = "Please keep your message to 200 characters or fewer."

  def show
    @chat_id = chat_session.current_id
    @messages = chat_store.load(@chat_id)
  end

  def create
    user_content = params[:message].to_s.strip
    return head :no_content if user_content.blank?
    return render_message_too_long if user_content.length > MAX_MESSAGE_LENGTH

    result = Chat::SubmitMessage.call(
      chat_id: chat_session.current_id,
      user_content: user_content
    )

    Chat::AssistantResponseJob.perform_later(
      chat_id: result.chat_id,
      stream_name: result.stream_name,
      messages: result.messages,
      assistant_dom_id: result.assistant_dom_id
    )

    render turbo_stream: result.turbo_streams(view_context)
  end

  def destroy
    chat_session.clear
    redirect_to root_path
  end

  private

  def chat_session
    @chat_session ||= Chat::Session.new(session)
  end

  def chat_store
    @chat_store ||= Chat::MessageStore.new
  end

  def render_message_too_long
    render turbo_stream: [
      turbo_stream.remove("starter-prompts"),
      turbo_stream.append(
        "messages",
        partial: "chats/message",
        locals: { role: "assistant", content: MESSAGE_TOO_LONG_RESPONSE, dom_id: "msg-#{SecureRandom.hex(4)}" }
      ),
      turbo_stream.replace("chat-form", partial: "chats/form")
    ], status: :unprocessable_entity
  end
end
