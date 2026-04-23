module Chat
  class MessageStore < Service
    EXPIRATION = 1.day

    def self.load(chat_id)
      new.load(chat_id)
    end

    def self.save(chat_id, messages)
      new.save(chat_id, messages)
    end

    def self.append(chat_id, message)
      new.append(chat_id, message)
    end

    def initialize(cache: Rails.cache)
      @cache = cache
    end

    def load(chat_id)
      @cache.read(cache_key(chat_id)) || []
    end

    def save(chat_id, messages)
      @cache.write(cache_key(chat_id), messages, expires_in: EXPIRATION)
    end

    def append(chat_id, message)
      messages = load(chat_id)
      messages << message
      save(chat_id, messages)
      messages
    end

    private

    def cache_key(chat_id)
      "chat:#{chat_id}:messages"
    end
  end
end
