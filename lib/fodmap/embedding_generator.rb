require "csv"
require "net/http"
require "json"
require "digest"
require "bigdecimal"
require "bigdecimal/util"

# Reads lib/FODMAP_content.csv, composes a descriptive text blob per food,
# requests an embedding from LM Studio's /v1/embeddings endpoint, and upserts
# into fodmap_foods. Idempotent: rows whose source_text + model hash have not
# changed are skipped.
#
# Target embedding model: nomic-embed-text-v1.5 (768 dim). The dimension is
# baked into the fodmap_foods.embedding column; swapping to a model with a
# different dimension requires a new migration.
module Fodmap
  class EmbeddingGenerator
    BATCH_SIZE = 16

    NUMERIC_COLUMNS = {
      mean_intake_g_per_day:       "Mean intake of food item g/day",
      fructose_g:                  "Fructose (g/100g)",
      glucose_g:                   "Glucose (g/100 g)",
      fructose_excess_glucose_g:   "Fructose in excess of glucose (g/100 g)",
      fructan_g:                   "Fructan (g/100g)",
      lactose_g:                   "Lactose (g/100g)",
      gos_g:                       "GOS (g/100 g)",
      polyol_g:                    "Polyol (g/100 g)",
      total_fodmap_g:              "Total FODMAP content (g/100 g)"
    }.freeze

    def initialize(csv_path: Rails.root.join("lib/FODMAP_content.csv"))
      @csv_path = csv_path
      @model_id = ENV.fetch("LM_STUDIO_EMBED_MODEL") { "text-embedding-nomic-embed-text-v1.5" }
      @updated = 0
      @skipped = 0
    end

    def call
      foods = grouped_foods
      foods.each_slice(BATCH_SIZE) { |slice| process_batch(slice) }

      Rails.logger.info("[embed] done — updated=#{@updated} skipped=#{@skipped} total=#{foods.size}")
      puts "[embed] done — updated=#{@updated} skipped=#{@skipped} total=#{foods.size}"
    end

    private

    # Parse the CSV and merge duplicate rows (same food across Category groups)
    # into a single record with combined categories.
    def grouped_foods
      groups = {}

      CSV.foreach(@csv_path, headers: true) do |row|
        name = normalize_name(row["Food items"])
        next if name.blank?

        key = name.downcase
        category = row["Category"].to_s.strip

        if groups.key?(key)
          groups[key][:categories] << category unless category.empty? || groups[key][:categories].include?(category)
          check_numeric_consistency!(groups[key], row)
        else
          groups[key] = {
            name: name,
            categories: category.empty? ? [] : [category],
            numerics: extract_numerics(row),
            analytical_method: row["Analytical method"].to_s.strip,
            comments: row["Comments"].to_s.strip
          }
        end
      end

      groups.values
    end

    def process_batch(foods)
      pending = foods.filter_map do |food|
        source_text = build_source_text(food)
        source_hash = Digest::SHA256.hexdigest(source_text + @model_id)

        existing = FodmapFood.find_by(name: food[:name])
        if existing && existing.source_hash == source_hash
          @skipped += 1
          log_food(food, "skipped")
          nil
        else
          food.merge(source_text: source_text, source_hash: source_hash, record: existing)
        end
      end

      return if pending.empty?

      vectors = embed_batch(pending.map { |f| f[:source_text] })

      pending.each_with_index do |food, i|
        upsert(food, vectors[i])
        @updated += 1
        log_food(food, food[:record] ? "updated" : "inserted")
      end
    end

    def upsert(food, vector)
      attrs = {
        name:              food[:name],
        categories:        food[:categories],
        analytical_method: food[:analytical_method].presence,
        comments:          food[:comments].presence,
        source_text:       food[:source_text],
        source_hash:       food[:source_hash],
        embedding:         vector
      }.merge(food[:numerics])

      if food[:record]
        food[:record].update!(attrs)
      else
        FodmapFood.create!(attrs)
      end
    end

    def build_source_text(food)
      n = food[:numerics]
      categories = food[:categories].join(", ")
      lines = []
      lines << "Food: #{food[:name]}"
      lines << "FODMAP categories: #{categories}" unless categories.empty?
      lines << "Per 100g — fructose: #{fmt(n[:fructose_g])}g, " \
               "glucose: #{fmt(n[:glucose_g])}g, " \
               "fructose in excess of glucose: #{fmt(n[:fructose_excess_glucose_g])}g, " \
               "fructan: #{fmt(n[:fructan_g])}g, " \
               "lactose: #{fmt(n[:lactose_g])}g, " \
               "GOS: #{fmt(n[:gos_g])}g, " \
               "polyols: #{fmt(n[:polyol_g])}g, " \
               "total FODMAP: #{fmt(n[:total_fodmap_g])}g."
      if n[:mean_intake_g_per_day]
        lines << "Mean intake: #{fmt(n[:mean_intake_g_per_day])} g/day."
      end
      lines << "Analytical method: #{food[:analytical_method]}." unless food[:analytical_method].empty?
      lines << "Notes: #{food[:comments]}." unless food[:comments].empty?
      lines.join("\n")
    end

    def fmt(value)
      return "0" if value.nil?
      stripped = value.to_s("F").sub(/\.?0+\z/, "")
      stripped.empty? ? "0" : stripped
    end

    def extract_numerics(row)
      NUMERIC_COLUMNS.each_with_object({}) do |(attr, header), h|
        h[attr] = parse_decimal(row[header])
      end
    end

    # Strip parenthetical references like "2.6 (3, 4)" → 2.6. Empty / missing
    # cells become nil so we can tell "unknown" from "zero".
    def parse_decimal(value)
      return nil if value.nil?
      cleaned = value.to_s.gsub(/\([^)]*\)/, "").strip
      return nil if cleaned.empty?
      BigDecimal(cleaned)
    rescue ArgumentError
      nil
    end

    def normalize_name(raw)
      raw.to_s.strip.gsub(/\s+/, " ")
    end

    def check_numeric_consistency!(existing, row)
      new_numerics = extract_numerics(row)
      diffs = NUMERIC_COLUMNS.keys.select do |attr|
        a = existing[:numerics][attr]
        b = new_numerics[attr]
        a != b && !(a.nil? && b.nil?)
      end
      return if diffs.empty?

      Rails.logger.warn(
        "[embed] numeric divergence for #{existing[:name]}: #{diffs.inspect} " \
        "(keeping first occurrence)"
      )
    end

    def embed_batch(texts)
      uri = LmStudio::EMBEDDINGS_ENDPOINT
      body = { model: @model_id, input: texts }.to_json

      response = post_with_retry(uri, body)
      json = JSON.parse(response.body)
      data = json["data"] || []
      raise "Embedding response missing data (got #{json.inspect})" if data.size != texts.size
      data.sort_by { |d| d["index"] }.map { |d| d["embedding"] }
    end

    def post_with_retry(uri, body)
      attempts = 0
      begin
        attempts += 1
        http = Net::HTTP.new(uri.host, uri.port)
        http.read_timeout = 120

        req = Net::HTTP::Post.new(uri.path, "Content-Type" => "application/json")
        req.body = body

        response = http.request(req)
        unless response.is_a?(Net::HTTPSuccess)
          raise "LM Studio /v1/embeddings returned #{response.code}: #{response.body}"
        end
        response
      rescue => e
        if attempts < 2
          Rails.logger.warn("[embed] batch failed (#{e.class}: #{e.message}) — retrying")
          sleep 1
          retry
        end
        raise
      end
    end

    def log_food(food, status)
      tag = food[:categories].empty? ? "" : " (#{food[:categories].join(", ").downcase})"
      line = "[embed] #{food[:name]}#{tag} #{status}"
      Rails.logger.info(line)
      puts line
    end
  end
end
