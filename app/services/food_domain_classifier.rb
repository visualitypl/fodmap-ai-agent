require "net/http"
require "json"

class FoodDomainClassifier < Service
  SYSTEM_PROMPT = "You are a classifier. Reply with exactly one word: " \
    "`yes` if the user's message is about food, cooking, ingredients, diet, " \
    "nutrition, recipes, restaurants, or FODMAP. Otherwise reply `no`. " \
    "No punctuation, no explanation."

  def initialize(user_message)
    @user_message = user_message.to_s
  end

  def call
    uri = LmStudio::ENDPOINT
    http = Net::HTTP.new(uri.host, uri.port)
    http.read_timeout = 30

    request = Net::HTTP::Post.new(uri.path, "Content-Type" => "application/json")
    request.body = {
      messages: [
        { role: "system", content: SYSTEM_PROMPT },
        { role: "user", content: @user_message }
      ],
      temperature: 0,
      max_tokens: 256,
      stream: false
    }.to_json

    response = http.request(request)
    raise "LM Studio returned #{response.code}" unless response.is_a?(Net::HTTPSuccess)

    content = JSON.parse(response.body).dig("choices", 0, "message", "content").to_s
    content.strip.downcase.start_with?("y")
  rescue => e
    Rails.logger.warn("[FoodDomainClassifier] fail-open: #{e.class}: #{e.message}")
    true
  end
end
