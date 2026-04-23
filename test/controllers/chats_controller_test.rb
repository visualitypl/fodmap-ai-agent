require "test_helper"

class ChatsControllerTest < ActionController::TestCase
  include ActiveJob::TestHelper

  setup do
    @original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    @original_queue_adapter = ActiveJob::Base.queue_adapter
    ActiveJob::Base.queue_adapter = :test
  end

  teardown do
    clear_enqueued_jobs
    clear_performed_jobs
    ActiveJob::Base.queue_adapter = @original_queue_adapter
    Rails.cache = @original_cache
  end

  test "blank message returns no content" do
    post :create, params: { message: "   " }

    assert_response :no_content
    assert_enqueued_jobs 0
  end

  test "message longer than 200 characters is rejected" do
    session[:chat_id] = "chat-123"

    post :create, params: { message: "a" * 201 }, format: :turbo_stream

    assert_response :unprocessable_entity
    assert_enqueued_jobs 0
    assert_equal [], Chat::MessageStore.load("chat-123")
    assert_includes response.body, "Please keep your message to 200 characters or fewer."
    assert_includes response.body, "<turbo-stream action=\"append\" target=\"messages\">"
    assert_not_includes response.body, "a" * 201
  end

  test "show renders starter prompts when chat has no messages" do
    session[:chat_id] = "chat-123"

    get :show

    assert_response :success
    assert_includes response.body, "What is FODMAP?"
    assert_includes response.body, "Is banana, milk and honey low FODMAP?"
    assert_includes response.body, "Check these ingredients: garlic powder, onion, tomato paste"
    assert_includes response.body, "I ate pasta with mushrooms, cream, and parmesan"
    assert_includes response.body, "id=\"starter-prompts\""
  end

  test "show does not render starter prompts when chat has messages" do
    session[:chat_id] = "chat-123"
    Chat::MessageStore.save("chat-123", [ { "role" => "user", "content" => "Check banana" } ])

    get :show

    assert_response :success
    assert_includes response.body, "Check banana"
    assert_not_includes response.body, "What is FODMAP?"
    assert_not_includes response.body, "Is banana, milk and honey low FODMAP?"
    assert_not_includes response.body, "Check these ingredients: garlic powder, onion, tomato paste"
    assert_not_includes response.body, "I ate pasta with mushrooms, cream, and parmesan"
    assert_not_includes response.body, "id=\"starter-prompts\""
  end

  test "valid message appends user message and renders turbo placeholders" do
    session[:chat_id] = "chat-123"

    assert_enqueued_with(job: Chat::AssistantResponseJob) do
      post :create, params: { message: "  Is banana low FODMAP?  " }, format: :turbo_stream
    end

    assert_response :success
    assert_equal(
      [ { "role" => "user", "content" => "Is banana low FODMAP?" } ],
      Chat::MessageStore.load("chat-123")
    )
    assert_includes response.body, "<turbo-stream action=\"remove\" target=\"starter-prompts\">"
    assert_includes response.body, "<turbo-stream action=\"append\" target=\"messages\">"
    assert_includes response.body, "Is banana low FODMAP?"
    assert_includes response.body, "Assistant is typing"
    assert_includes response.body, "<turbo-stream action=\"replace\" target=\"chat-form\">"
  end

  test "starter prompt submission appends exact prompt and enqueues assistant response" do
    session[:chat_id] = "chat-123"
    prompt = "Is banana, milk and honey low FODMAP?"

    assert_enqueued_with(job: Chat::AssistantResponseJob) do
      post :create, params: { message: prompt }, format: :turbo_stream
    end

    assert_response :success
    assert_equal(
      [ { "role" => "user", "content" => prompt } ],
      Chat::MessageStore.load("chat-123")
    )
    assert_includes response.body, prompt
    assert_includes response.body, "<turbo-stream action=\"remove\" target=\"starter-prompts\">"
  end

  test "destroy clears stored messages and redirects" do
    session[:chat_id] = "chat-123"
    Chat::MessageStore.save("chat-123", [ { "role" => "user", "content" => "Check banana" } ])

    delete :destroy

    assert_redirected_to root_path
    assert_equal [], Chat::MessageStore.load("chat-123")
  end

  test "destroy redirect renders starter prompts" do
    session[:chat_id] = "chat-123"
    Chat::MessageStore.save("chat-123", [ { "role" => "user", "content" => "Check banana" } ])

    delete :destroy
    assert_redirected_to root_path
    get :show

    assert_response :success
    assert_includes response.body, "What is FODMAP?"
    assert_includes response.body, "Is banana, milk and honey low FODMAP?"
    assert_includes response.body, "Check these ingredients: garlic powder, onion, tomato paste"
    assert_includes response.body, "I ate pasta with mushrooms, cream, and parmesan"
    assert_includes response.body, "id=\"starter-prompts\""
  end
end
