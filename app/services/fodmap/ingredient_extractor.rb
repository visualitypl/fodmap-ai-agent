require "json"
require "net/http"

module Fodmap
  class IngredientExtractor < Service
    SYSTEM_PROMPT = <<~PROMPT.freeze
      Extract only the ingredient or food names explicitly mentioned in the user's message.
      Return base ingredient names when possible.
      Ignore quantities, measurements, cooking actions, and filler words.
      Do not invent ingredients that are not present.
      Reply with JSON only using this shape:
      {"ingredients":["banana","milk","honey"]}
    PROMPT

    def initialize(text)
      @text = text.to_s
    end

    def call
      return [] if @text.blank?

      content = response_content
      parse_ingredients(content)
    rescue => e
      Rails.logger.warn("[Fodmap::IngredientExtractor] #{e.class}: #{e.message}")
      []
    end

    private

    def response_content
      uri = LmStudio::ENDPOINT
      http = Net::HTTP.new(uri.host, uri.port)
      http.read_timeout = 60

      request = Net::HTTP::Post.new(uri.path, "Content-Type" => "application/json")
      request.body = request_body.to_json

      response = http.request(request)
      raise "LM Studio returned #{response.code}" unless response.is_a?(Net::HTTPSuccess)

      JSON.parse(response.body).dig("choices", 0, "message", "content").to_s
    end

    def request_body
      body = {
        messages: [
          { role: "system", content: SYSTEM_PROMPT },
          { role: "user", content: @text }
        ],
        temperature: 0,
        max_tokens: 256,
        stream: false
      }

      model = ENV["LM_STUDIO_CHAT_MODEL"].to_s.strip
      body[:model] = model if model.present?
      body
    end

    def parse_ingredients(content)
      parsed = JSON.parse(extract_json_object(content))

      Array(parsed["ingredients"])
        .filter_map { |ingredient| normalize_ingredient(ingredient) }
        .uniq
    end

    def extract_json_object(content)
      stripped = content.to_s.strip
      fenced_match = stripped.match(/\A```(?:json)?\s*(\{.*\})\s*```\z/m)
      return fenced_match[1] if fenced_match

      json = stripped[/\{.*\}/m]
      raise JSON::ParserError, "No JSON object found" if json.blank?

      json
    end

    def normalize_ingredient(value)
      normalized = value.to_s.downcase.gsub(/[[:space:]]+/, " ").strip
      normalized.presence
    end
  end
end
