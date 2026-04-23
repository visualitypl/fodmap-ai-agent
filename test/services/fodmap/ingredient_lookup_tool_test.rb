require "test_helper"

module Fodmap
  class IngredientLookupToolTest < ActiveSupport::TestCase
    test "returns one structured result per extracted ingredient" do
      banana = FodmapFood.new(
        name: "Banana",
        categories: [ "Fructose", "Fructan" ],
        mean_intake_g_per_day: BigDecimal("12.300"),
        fructose_g: BigDecimal("2.600"),
        glucose_g: BigDecimal("4.400"),
        fructose_excess_glucose_g: BigDecimal("0.000"),
        fructan_g: BigDecimal("0.500"),
        lactose_g: BigDecimal("0.000"),
        gos_g: BigDecimal("0.000"),
        polyol_g: BigDecimal("0.000"),
        total_fodmap_g: BigDecimal("0.500"),
        comments: "Mean value ripe and firm."
      )

      matcher_results = {
        "banana" => {
          query: "banana",
          status: "matched",
          match_type: "exact",
          food: banana,
          candidates: [],
          score: nil
        },
        "honey" => {
          query: "honey",
          status: "not_found",
          match_type: nil,
          food: nil,
          candidates: [],
          score: nil
        }
      }

      stub_singleton_method(IngredientExtractor, :call, [ "banana", "honey" ]) do
        stub_singleton_method(FoodMatcher, :call, ->(ingredient) { matcher_results.fetch(ingredient) }) do
          payload = IngredientLookupTool.call("banana and honey")

          assert_equal 2, payload[:ingredients].size
          banana_payload = payload[:ingredients].first
          honey_payload = payload[:ingredients].second

          assert_equal "banana", banana_payload[:query]
          assert_equal "Banana", banana_payload[:matched_name]
          assert_equal "2.600", banana_payload[:fructose_g]
          assert_equal "0.500", banana_payload[:total_fodmap_g]

          assert_equal "honey", honey_payload[:query]
          assert_equal "not_found", honey_payload[:status]
          assert_nil honey_payload[:matched_name]
        end
      end
    end
  end
end
