module Chat
  class Session < Service
    def initialize(session, id_generator: -> { SecureRandom.hex(8) })
      @session = session
      @id_generator = id_generator
    end

    def current_id
      @session[:chat_id] ||= @id_generator.call
    end

    def clear
      MessageStore.save(@session[:chat_id], []) if @session[:chat_id]
    end
  end
end
