module Fodmap
  class IngredientLookupTool < Service
    NUMERIC_FIELDS = %i[
      fructose_g
      glucose_g
      fructan_g
      lactose_g
      gos_g
      polyol_g
      total_fodmap_g
    ].freeze

    def initialize(text)
      @text = text.to_s
    end

    def call
      ingredients = IngredientExtractor.call(@text)

      {
        ingredients: ingredients.map do |ingredient|
          serialize_match(FoodMatcher.call(ingredient))
        end
      }
    end

    private

    def serialize_match(result)
      base = {
        query: result[:query],
        status: result[:status],
        match_type: result[:match_type],
        score: result[:score]
      }

      base[:candidates] = result[:candidates] if result[:candidates].present?

      food = result[:food]
      return base unless food

      base.merge(
        matched_name: food.name,
        categories: food.categories,
        analytical_method: food.analytical_method,
        comments: food.comments
      ).merge(serialize_numeric_fields(food))
    end

    def serialize_numeric_fields(food)
      NUMERIC_FIELDS.each_with_object({}) do |field, attrs|
        attrs[field] = format_decimal(food.public_send(field))
      end
    end

    def format_decimal(value)
      return nil if value.nil?

      format("%.3f", value)
    end
  end
end
