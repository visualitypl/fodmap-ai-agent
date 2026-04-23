class FodmapFood < ApplicationRecord
  has_neighbors :embedding

  scope :by_similarity, ->(vec) { nearest_neighbors(:embedding, vec, distance: "cosine") }
end
