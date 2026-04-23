module Fodmap
  class FoodMatcher < Service
    LOOKUP_LIMIT = 3
    MAX_EMBEDDING_DISTANCE = 0.18
    AMBIGUOUS_DISTANCE_GAP = 0.02
    PREPARATION_SUFFIXES = %w[raw fresh dried powder powdered].freeze

    def initialize(query)
      @query = query.to_s
      @normalized_query = normalize_lookup(@query)
    end

    def call
      return not_found if @normalized_query.blank?

      exact_foods = foods_matching_exact_name(@normalized_query)
      return matched(exact_foods.first, match_type: "exact") if exact_foods.one?
      return ambiguous(exact_foods, match_type: "exact") if exact_foods.many?

      normalized_variants.each do |variant|
        foods = foods_matching_normalized_name(variant)
        return matched(foods.first, match_type: "normalized") if foods.one?
        return ambiguous(foods, match_type: "normalized") if foods.many?
      end

      embedding_match
    rescue => e
      Rails.logger.warn("[Fodmap::FoodMatcher] #{@query.inspect} failed: #{e.class}: #{e.message}")
      not_found
    end

    private

    def foods_matching_exact_name(value)
      FodmapFood.where("LOWER(name) = ?", value).to_a
    end

    def foods_matching_normalized_name(value)
      all_foods.select { |food| normalize_lookup(food.name) == value }
    end

    def normalized_variants
      variants = []
      base = @normalized_query

      variants << base.singularize if base.singularize != base

      stripped_suffix = strip_suffix(base)
      if stripped_suffix != base
        variants << stripped_suffix
        variants << stripped_suffix.singularize if stripped_suffix.singularize != stripped_suffix
      end

      variants.uniq
    end

    def strip_suffix(value)
      words = value.split
      return value if words.size < 2
      return value unless PREPARATION_SUFFIXES.include?(words.last)

      words[0...-1].join(" ")
    end

    def normalize_lookup(value)
      value.to_s
        .downcase
        .gsub(/[[:punct:]]+/, " ")
        .gsub(/[[:space:]]+/, " ")
        .strip
    end

    def all_foods
      @all_foods ||= FodmapFood.all.to_a
    end

    def embedding_match
      vector = QueryEmbedder.call(@query)
      return not_found if vector.blank?

      candidates = FodmapFood.by_similarity(vector).limit(LOOKUP_LIMIT).to_a
      return not_found if candidates.empty?

      best = candidates.first
      best_distance = distance_for(best)
      return not_found(candidates: candidates) if best_distance.nil? || best_distance > MAX_EMBEDDING_DISTANCE

      if ambiguous_embedding?(candidates, best_distance)
        return ambiguous(candidates, match_type: "embedding")
      end

      matched(best, match_type: "embedding", score: similarity_for(best), candidates: serialize_candidates(candidates))
    end

    def ambiguous_embedding?(candidates, best_distance)
      second = candidates.second
      return false unless second

      second_distance = distance_for(second)
      return false if second_distance.nil? || second_distance > MAX_EMBEDDING_DISTANCE

      (second_distance - best_distance) <= AMBIGUOUS_DISTANCE_GAP
    end

    def distance_for(food)
      return nil unless food.respond_to?(:neighbor_distance)

      food.neighbor_distance.to_f
    end

    def similarity_for(food)
      distance = distance_for(food)
      return nil if distance.nil?

      (1.0 - distance).round(4)
    end

    def matched(food, match_type:, score: nil, candidates: nil)
      {
        query: @query,
        status: "matched",
        match_type: match_type,
        food: food,
        candidates: candidates || [],
        score: score
      }
    end

    def ambiguous(foods, match_type:)
      {
        query: @query,
        status: "ambiguous",
        match_type: match_type,
        food: nil,
        candidates: serialize_candidates(foods),
        score: nil
      }
    end

    def not_found(candidates: [])
      {
        query: @query,
        status: "not_found",
        match_type: nil,
        food: nil,
        candidates: serialize_candidates(candidates),
        score: nil
      }
    end

    def serialize_candidates(foods)
      Array(foods).first(LOOKUP_LIMIT).map do |food|
        { name: food.name, score: similarity_for(food) }
      end
    end
  end
end
