namespace :fodmap do
  desc "Read lib/FODMAP_content.csv, embed each unique food, and upsert into fodmap_foods"
  task embed: :environment do
    Fodmap::EmbeddingGenerator.new.call
  end
end
