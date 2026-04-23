class CreateFodmapFoods < ActiveRecord::Migration[8.1]
  # Embedding dimension is baked into this column and must match the model
  # configured via ENV["LM_STUDIO_EMBED_MODEL"]. Default target:
  # nomic-embed-text-v1.5 → 768 dims. Changing models with a different
  # dimension requires a new migration (you cannot alter vector length).
  EMBEDDING_DIMENSIONS = 768

  def change
    create_table :fodmap_foods do |t|
      t.string  :name, null: false
      t.string  :categories, array: true, default: [], null: false
      t.decimal :mean_intake_g_per_day, precision: 10, scale: 3
      t.decimal :fructose_g,                 precision: 10, scale: 3
      t.decimal :glucose_g,                  precision: 10, scale: 3
      t.decimal :fructose_excess_glucose_g,  precision: 10, scale: 3
      t.decimal :fructan_g,                  precision: 10, scale: 3
      t.decimal :lactose_g,                  precision: 10, scale: 3
      t.decimal :gos_g,                      precision: 10, scale: 3
      t.decimal :polyol_g,                   precision: 10, scale: 3
      t.decimal :total_fodmap_g,             precision: 10, scale: 3
      t.string  :analytical_method
      t.text    :comments
      t.text    :source_text, null: false
      t.string  :source_hash, null: false
      t.column  :embedding, "vector(#{EMBEDDING_DIMENSIONS})"

      t.timestamps
    end

    add_index :fodmap_foods, :name, unique: true
    add_index :fodmap_foods, :embedding, using: :ivfflat, opclass: :vector_cosine_ops
  end
end
