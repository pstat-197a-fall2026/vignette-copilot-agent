source("scripts/item_item_recommender.R")

test_games <- c(
  "Dota 2",
  "Team Fortress 2",
  "The Elder Scrolls V Skyrim"
)

for (game in test_games) {
  recommendations <- suppressWarnings(recommend_similar_games(game))
  stopifnot(
    nrow(recommendations) == 10L,
    identical(recommendations$rank, seq_len(10L)),
    !game %in% recommendations$recommended_game,
    all(recommendations$cosine_similarity > 0),
    all(recommendations$cosine_similarity <= 1),
    all(diff(recommendations$cosine_similarity) <= 0),
    all(recommendations$shared_users >= 2L),
    all(recommendations$recommended_game_users >= recommendations$shared_users),
    all(recommendations$input_game_users >= 2L)
  )
}

trimmed_input <- suppressWarnings(recommend_similar_games("  Dota 2  "))
plain_input <- suppressWarnings(recommend_similar_games("Dota 2"))
stopifnot(isTRUE(all.equal(trimmed_input, plain_input)))
full_ranking <- recommend_similar_games("Dota 2", top_n = NULL)
stopifnot(
  nrow(full_ranking) >= 10L,
  !"Dota 2" %in% full_ranking$recommended_game,
  all(full_ranking$shared_users >= 2L),
  all(diff(full_ranking$cosine_similarity) <= 0)
)

expect_error <- function(expression, expected_message) {
  error <- tryCatch(
    {
      force(expression)
      NULL
    },
    error = function(condition) condition
  )
  stopifnot(
    inherits(error, "error"),
    grepl(expected_message, conditionMessage(error), fixed = TRUE)
  )
}

expect_error(recommend_similar_games(""), "non-empty game name")
expect_error(recommend_similar_games(NA_character_), "non-empty game name")
expect_error(recommend_similar_games("not a game"), "Unknown game")
expect_error(recommend_similar_games("Dota 2", top_n = 0), "positive whole number")
expect_error(
  recommend_similar_games("Dota 2", top_n = 1e20),
  "positive whole number"
)

interaction_matrix <- readRDS(
  file.path("data", "processed", "user_game_log1p_matrix.rds")
)
game_support <- as.numeric(Matrix::colSums(interaction_matrix != 0))
single_user_game <- colnames(interaction_matrix)[which(game_support == 1L)[1]]
expect_error(
  recommend_similar_games(single_user_game),
  "Insufficient play history"
)

local({
  toy_path <- tempfile(fileext = ".rds")
  on.exit(unlink(toy_path), add = TRUE)
  toy_matrix <- Matrix::sparseMatrix(
    i = c(1, 2, 2, 3),
    j = c(1, 1, 2, 2),
    x = log1p(c(1, 2, 1, 2)),
    dims = c(3, 2),
    dimnames = list(c("u1", "u2", "u3"), c("seed", "partial_overlap"))
  )
  saveRDS(toy_matrix, toy_path)

  warning_message <- NULL
  recommendations <- withCallingHandlers(
    recommend_similar_games("seed", matrix_path = toy_path),
    warning = function(condition) {
      warning_message <<- conditionMessage(condition)
      invokeRestart("muffleWarning")
    }
  )
  stopifnot(
    nrow(recommendations) == 0L,
    grepl("Only 0 games", warning_message, fixed = TRUE)
  )
})

cat("Item-to-item recommender tests passed.\n")
