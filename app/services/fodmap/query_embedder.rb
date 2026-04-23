require "json"
require "net/http"

module Fodmap
  class QueryEmbedder < Service
    DEFAULT_MODEL = "text-embedding-nomic-embed-text-v1.5".freeze

    def initialize(text)
      @text = text.to_s.strip
      @model_id = ENV.fetch("LM_STUDIO_EMBED_MODEL", DEFAULT_MODEL)
    end

    def call
      return nil if @text.blank?

      uri = LmStudio::EMBEDDINGS_ENDPOINT
      http = Net::HTTP.new(uri.host, uri.port)
      http.read_timeout = 60

      request = Net::HTTP::Post.new(uri.path, "Content-Type" => "application/json")
      request.body = { model: @model_id, input: @text }.to_json

      response = http.request(request)
      raise "LM Studio returned #{response.code}" unless response.is_a?(Net::HTTPSuccess)

      JSON.parse(response.body).dig("data", 0, "embedding")
    rescue => e
      Rails.logger.warn("[Fodmap::QueryEmbedder] #{e.class}: #{e.message}")
      nil
    end
  end
end
