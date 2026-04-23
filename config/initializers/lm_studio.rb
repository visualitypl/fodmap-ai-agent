module LmStudio
  HOST = ENV.fetch("LM_STUDIO_HOST", "127.0.0.1")
  PORT = ENV.fetch("LM_STUDIO_PORT", "1234")
  BASE = "http://#{HOST}:#{PORT}"

  ENDPOINT            = URI("#{BASE}/v1/chat/completions")
  EMBEDDINGS_ENDPOINT = URI("#{BASE}/v1/embeddings")
end
