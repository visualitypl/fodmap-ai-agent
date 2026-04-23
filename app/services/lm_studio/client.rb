require "net/http"
require "json"

module LmStudio
  class Client < Service
    def initialize(endpoint: LmStudio::ENDPOINT, http_factory: nil)
      @endpoint = endpoint
      @http_factory = http_factory
    end

    def complete(messages, tools: nil, tool_choice: nil, temperature: 0.7)
      request = build_request(
        messages: messages,
        temperature: temperature,
        stream: false,
        tools: tools,
        tool_choice: tool_choice
      )

      response = http.request(request)
      raise "LM Studio returned #{response.code}" unless response.is_a?(Net::HTTPSuccess)

      JSON.parse(response.body).dig("choices", 0, "message") || {}
    end

    def stream(messages, temperature: 0.7)
      request = build_request(messages: messages, temperature: temperature, stream: true)

      http.request(request) do |response|
        raise "LM Studio returned #{response.code}" unless response.is_a?(Net::HTTPSuccess)

        buffer = +""
        response.read_body do |chunk|
          buffer << chunk
          while (idx = buffer.index("\n"))
            line = buffer.slice!(0..idx).strip
            next unless line.start_with?("data:")

            data = line.sub(/^data:\s*/, "")
            next if data.empty? || data == "[DONE]"

            begin
              delta = JSON.parse(data).dig("choices", 0, "delta", "content")
              yield(delta) unless delta.nil?
            rescue JSON::ParserError
              Rails.logger.warn("Skipping malformed LM Studio stream chunk: #{data.inspect}")
            end
          end
        end
      end
    end

    private

    def http
      (@http_factory || ->(host, port) { Net::HTTP.new(host, port) }).call(@endpoint.host, @endpoint.port).tap do |client|
        client.read_timeout = 300
      end
    end

    def build_request(messages:, temperature:, stream:, tools: nil, tool_choice: nil)
      Net::HTTP::Post.new(@endpoint.path, "Content-Type" => "application/json").tap do |request|
        body = { messages: messages, temperature: temperature, stream: stream }
        body[:tools] = tools if tools
        body[:tool_choice] = tool_choice if tool_choice
        request.body = body.to_json
      end
    end
  end
end
