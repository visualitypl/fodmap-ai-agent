require "test_helper"

module Chat
  class MessageStoreTest < ActiveSupport::TestCase
    test "loads empty array when no messages are stored" do
      store = MessageStore.new(cache: ActiveSupport::Cache::MemoryStore.new)

      assert_equal [], store.load("abc")
    end

    test "saves and appends messages using the chat cache key" do
      cache = ActiveSupport::Cache::MemoryStore.new
      store = MessageStore.new(cache: cache)

      store.save("abc", [ { "role" => "user", "content" => "Hi" } ])
      messages = store.append("abc", { "role" => "assistant", "content" => "Hello" })

      assert_equal [
        { "role" => "user", "content" => "Hi" },
        { "role" => "assistant", "content" => "Hello" }
      ], messages
      assert_equal messages, cache.read("chat:abc:messages")
    end
  end
end
