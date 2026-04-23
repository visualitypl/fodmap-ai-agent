require "test_helper"
require "delegate"

module Fodmap
  class FoodMatcherTest < ActiveSupport::TestCase
    setup do
      FodmapFood.delete_all
    end

    test "exact matches by name" do
      banana = create_food!("Banana")

      result = FoodMatcher.call("banana")

      assert_equal "matched", result[:status]
      assert_equal "exact", result[:match_type]
      assert_equal banana, result[:food]
    end

    test "normalized matching strips punctuation and pluralizes safely" do
      onion = create_food!("Onion")

      result = FoodMatcher.call("onions!!!")

      assert_equal "matched", result[:status]
      assert_equal "normalized", result[:match_type]
      assert_equal onion, result[:food]
    end

    test "embedding fallback returns ambiguous when top candidates are too close" do
      milk_one = create_food!("Medium fat milk 1.5 %")
      milk_two = create_food!("Milk fat 3%")
      ranked = FakeNeighborRelation.new([
        FakeNeighborRecord.new(milk_one, 0.08),
        FakeNeighborRecord.new(milk_two, 0.09)
      ])

      stub_singleton_method(QueryEmbedder, :call, [ 0.1, 0.2 ]) do
        stub_singleton_method(FodmapFood, :by_similarity, ranked) do
          result = FoodMatcher.call("milk")

          assert_equal "ambiguous", result[:status]
          assert_equal "embedding", result[:match_type]
          assert_equal [ "Medium fat milk 1.5 %", "Milk fat 3%" ], result[:candidates].map { |candidate| candidate[:name] }
        end
      end
    end

    test "low-confidence embedding matches return not_found" do
      tomato = create_food!("Tomato")
      ranked = FakeNeighborRelation.new([ FakeNeighborRecord.new(tomato, 0.42) ])

      stub_singleton_method(QueryEmbedder, :call, [ 0.1, 0.2 ]) do
        stub_singleton_method(FodmapFood, :by_similarity, ranked) do
          result = FoodMatcher.call("dragonfruit powder")

          assert_equal "not_found", result[:status]
        end
      end
    end

    private

    def create_food!(name)
      FodmapFood.create!(
        name: name,
        source_hash: SecureRandom.hex(8),
        source_text: "Food: #{name}"
      )
    end

    class FakeNeighborRelation
      def initialize(records)
        @records = records
      end

      def limit(_count)
        self
      end

      def to_a
        @records
      end
    end

    class FakeNeighborRecord < SimpleDelegator
      attr_reader :neighbor_distance

      def initialize(food, neighbor_distance)
        super(food)
        @neighbor_distance = neighbor_distance
      end
    end
  end
end
