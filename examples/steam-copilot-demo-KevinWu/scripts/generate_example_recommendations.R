# Recreate the fixed example tables used in the teaching materials.
# Run from the project root with:
#   Rscript scripts/generate_example_recommendations.R

source(file.path("scripts", "item_item_recommender.R"))
source(file.path("scripts", "user_item_recommender.R"))

example_games <- c(
  "Dota 2",
  "Team Fortress 2",
  "The Elder Scrolls V Skyrim"
)
item_examples <- do.call(
  rbind,
  lapply(example_games, function(game) {
    recommendations <- recommend_similar_games(game)
    data.frame(
      input_game = rep(game, nrow(recommendations)),
      recommendations,
      stringsAsFactors = FALSE
    )
  })
)

example_users <- c("62990992", "11403772", "138941587")
user_examples <- do.call(
  rbind,
  lapply(example_users, function(user) {
    recommend_games_for_user(user)
  })
)

write.csv(
  item_examples,
  file.path("outputs", "tables", "item_item_recommendation_examples.csv"),
  row.names = FALSE,
  fileEncoding = "UTF-8"
)
write.csv(
  user_examples,
  file.path("outputs", "tables", "user_item_recommendation_examples.csv"),
  row.names = FALSE,
  fileEncoding = "UTF-8"
)

cat(
  "Wrote", nrow(item_examples), "item recommendations and",
  nrow(user_examples), "user recommendations to outputs/tables/.\n"
)
