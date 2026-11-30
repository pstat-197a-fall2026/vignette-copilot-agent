source("scripts/item_item_recommender.R")

expect_error <- function(expression, pattern) {
  error <- tryCatch(
    {
      force(expression)
      NULL
    },
    error = function(condition) condition
  )
  stopifnot(inherits(error, "error"),
            grepl(pattern, conditionMessage(error), fixed = TRUE))
}

local({
  matrix <- Matrix::sparseMatrix(
    i = c(1, 1, 2, 2, 3, 3, 4, 4, 5, 5),
    j = c(1, 2, 1, 2, 1, 3, 2, 3, 1, 3),
    x = c(1, 1, 1, 2, 1, 1, 2, 1, 1, 2),
    dims = c(5, 3),
    dimnames = list(
      c("u1", "u2", "u3", "u4", "u5"),
      c("Seed", "Alpha", "Beta")
    )
  )
  fixture_path <- tempfile(fileext = ".rds")
  saveRDS(matrix, fixture_path)
  on.exit(unlink(fixture_path), add = TRUE)

  result <- recommend_similar_games(
    "Seed", top_n = NULL, matrix_path = fixture_path
  )

  stopifnot(
    nrow(result) == 2L,
    !"Seed" %in% result$recommended_game,
    all(result$shared_users >= 2L),
    all(result$recommended_game %in% c("Alpha", "Beta")),
    identical(result$recommended_game, c("Beta", "Alpha")),
    isTRUE(all.equal(
      result$cosine_similarity,
      c(3 / sqrt(24), 3 / sqrt(36)),
      tolerance = 1e-12
    )),
    identical(result$shared_users, c(2L, 2L))
  )

  filtered <- recommend_similar_games(
    "Seed",
    top_n = 1,
    exclude_games = "Alpha",
    matrix_path = fixture_path
  )
  stopifnot(
    nrow(filtered) == 1L,
    filtered$recommended_game == "Beta"
  )

  exclude_top <- recommend_similar_games(
    "Seed",
    top_n = 1,
    exclude_games = "Beta",
    matrix_path = fixture_path
  )
  stopifnot(
    nrow(exclude_top) == 1L,
    exclude_top$recommended_game == "Alpha"
  )

  tie_matrix <- Matrix::sparseMatrix(
    i = c(1, 1, 1, 2, 2, 2, 3, 3, 3),
    j = c(1, 2, 3, 1, 2, 3, 1, 2, 3),
    x = rep(1, 9),
    dims = c(3, 3),
    dimnames = list(
      c("u1", "u2", "u3"),
      c("Seed", "Alpha", "Gamma")
    )
  )
  tie_path <- tempfile(fileext = ".rds")
  saveRDS(tie_matrix, tie_path)
  on.exit(unlink(tie_path), add = TRUE)
  tied <- recommend_similar_games(
    "Seed", top_n = NULL, matrix_path = tie_path
  )
  stopifnot(
    identical(tied$recommended_game, c("Alpha", "Gamma")),
    isTRUE(all.equal(
      tied$cosine_similarity,
      c(1, 1),
      tolerance = 1e-12
    ))
  )

  no_overlap <- Matrix::sparseMatrix(
    i = c(1, 2, 3),
    j = c(1, 1, 2),
    x = c(1, 1, 1),
    dims = c(3, 2),
    dimnames = list(c("u1", "u2", "u3"), c("Seed", "NoSupport"))
  )
  no_overlap_path <- tempfile(fileext = ".rds")
  saveRDS(no_overlap, no_overlap_path)
  on.exit(unlink(no_overlap_path), add = TRUE)

  empty <- withCallingHandlers(
    recommend_similar_games(
      "Seed", top_n = 10, matrix_path = no_overlap_path
    ),
    warning = function(condition) invokeRestart("muffleWarning")
  )
  stopifnot(nrow(empty) == 0L)

  expect_error(
    recommend_similar_games("Unknown", matrix_path = fixture_path),
    "Unknown game"
  )
  expect_error(
    recommend_similar_games("Seed", top_n = 0, matrix_path = fixture_path),
    "positive whole number"
  )

  no_history <- Matrix::sparseMatrix(
    i = c(1), j = c(1), x = c(1),
    dims = c(1, 1),
    dimnames = list("u1", "Lone")
  )
  no_history_path <- tempfile(fileext = ".rds")
  saveRDS(no_history, no_history_path)
  on.exit(unlink(no_history_path), add = TRUE)
  expect_error(
    recommend_similar_games("Lone", matrix_path = no_history_path),
    "Insufficient play history"
  )
})

real_matrix <- readRDS("data/processed/user_game_log1p_matrix.rds")
games <- c(
  "Dota 2",
  "Team Fortress 2",
  "The Elder Scrolls V Skyrim"
)

for (game in games) {
  stopifnot(game %in% colnames(real_matrix))
  recommendations <- recommend_similar_games(game, top_n = 10)
  stopifnot(
    nrow(recommendations) <= 10L,
    !"game" %in% recommendations$recommended_game,
    !"Seed" %in% recommendations$recommended_game,
    !game %in% recommendations$recommended_game,
    all(recommendations$shared_users >= 2L),
    all(recommendations$cosine_similarity > 0),
    all(recommendations$cosine_similarity <= 1),
    identical(recommendations$rank, seq_len(nrow(recommendations)))
  )
}

full <- recommend_similar_games("Dota 2", top_n = NULL)
stopifnot(
  nrow(full) >= 10L,
  !"Dota 2" %in% full$recommended_game,
  all(full$shared_users >= 2L)
)

cat("Item-to-item recommender tests passed.\n")
