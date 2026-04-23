# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_04_23_000002) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "vector"

  create_table "fodmap_foods", force: :cascade do |t|
    t.string "analytical_method"
    t.string "categories", default: [], null: false, array: true
    t.text "comments"
    t.datetime "created_at", null: false
    t.vector "embedding", limit: 768
    t.decimal "fructan_g", precision: 10, scale: 3
    t.decimal "fructose_excess_glucose_g", precision: 10, scale: 3
    t.decimal "fructose_g", precision: 10, scale: 3
    t.decimal "glucose_g", precision: 10, scale: 3
    t.decimal "gos_g", precision: 10, scale: 3
    t.decimal "lactose_g", precision: 10, scale: 3
    t.decimal "mean_intake_g_per_day", precision: 10, scale: 3
    t.string "name", null: false
    t.decimal "polyol_g", precision: 10, scale: 3
    t.string "source_hash", null: false
    t.text "source_text", null: false
    t.decimal "total_fodmap_g", precision: 10, scale: 3
    t.datetime "updated_at", null: false
    t.index ["embedding"], name: "index_fodmap_foods_on_embedding", opclass: :vector_cosine_ops, using: :ivfflat
    t.index ["name"], name: "index_fodmap_foods_on_name", unique: true
  end
end
