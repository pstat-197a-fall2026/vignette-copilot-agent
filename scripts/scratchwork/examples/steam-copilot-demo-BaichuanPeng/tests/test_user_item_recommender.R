source("scripts/user_item_recommender.R")

expect_error <- function(expression, pattern) {
  error <- tryCatch(
    {
      force(expression)
      NULL
    },
    error = function(condition) condition
  )
  stopifnot(
    inherits(error, "error"),
    grepl(pattern, conditionMessage(error), fixed = TRUE)
  )
}

local({
  matrix <- Matrix::sparseMatrix(
    i = c(1, 1, 2, 2, 3, 3),
    j = c(1, 2, 1, 3, 2, 3),
    x = c(1, 1, 1, 2, 1, 1),
    dims = c(3, 3),
    dimnames = list(
      c("u1", "u2", "u3"),
      c("A", "B", "C")
    )
  )
  fixture_path <- tempfile(fileext = ".rds")
  saveRDS(matrix, fixture_path)
  on.exit(unlink(fixture_path), add = TRUE)

  result <- recommend_for_user("u1", top_n = 10, matrix_path = fixture_path)

  u1_norm <- sqrt(2)
  u2_similarity <- 1 / sqrt(10)
  u3_similarity <- 1 / sqrt(4)
  stopifnot(
    nrow(result) == 1L,
    result$recommended_game == "C",
    !"A" %in% result$recommended_game,
    !"B" %in% result$recommended_game,
    isTRUE(all.equal(
      result$weighted_score,
      u2_similarity * 2 + u3_similarity * 1,
      tolerance = 1e-12
    )),
    result$neighbor_support == 2L,
    result$target_history_count == 2L,
    result$positive_neighbor_count == 2L
  )

  tie_matrix <- Matrix::sparseMatrix(
    i = c(1, 1, 2, 2, 3, 3),
    j = c(1, 2, 1, 3, 2, 4),
    x = rep(1, 6),
    dims = c(3, 4),
    dimnames = list(
      c("u1", "u2", "u3"),
      c("A", "B", "C", "D")
    )
  )
  tie_path <- tempfile(fileext = ".rds")
  saveRDS(tie_matrix, tie_path)
  on.exit(unlink(tie_path), add = TRUE)
  tied <- recommend_for_user(
    "u1", top_n = 10, matrix_path = tie_path
  )
  stopifnot(
    identical(tied$recommended_game, c("C", "D")),
    isTRUE(all.equal(
      tied$weighted_score,
      c(0.5, 0.5),
      tolerance = 1e-12
    ))
  )

  unknown_matrix <- Matrix::sparseMatrix(
    i = c(1, 2), j = c(1, 2), x = c(1, 1),
    dims = c(2, 2),
    dimnames = list(c("u1", "u2"), c("A", "B"))
  )
  unknown_path <- tempfile(fileext = ".rds")
  saveRDS(unknown_matrix, unknown_path)
  on.exit(unlink(unknown_path), add = TRUE)

  expect_error(
    recommend_for_user("missing", matrix_path = unknown_path),
    "Unknown user"
  )
  expect_error(
    recommend_for_user("u1", top_n = 0, matrix_path = unknown_path),
    "positive whole number"
  )

  lone_matrix <- Matrix::sparseMatrix(
    i = c(1), j = c(1), x = c(1),
    dims = c(1, 1),
    dimnames = list("u1", "A")
  )
  lone_path <- tempfile(fileext = ".rds")
  saveRDS(lone_matrix, lone_path)
  on.exit(unlink(lone_path), add = TRUE)
  expect_error(
    recommend_for_user("u1", matrix_path = lone_path),
    "Insufficient play history"
  )

  no_neighbor_matrix <- Matrix::sparseMatrix(
    i = c(1, 1, 2, 3),
    j = c(1, 2, 3, 4),
    x = c(1, 1, 1, 1),
    dims = c(3, 4),
    dimnames = list(c("u1", "u2", "u3"), c("A", "B", "C", "D"))
  )
  no_neighbor_path <- tempfile(fileext = ".rds")
  saveRDS(no_neighbor_matrix, no_neighbor_path)
  on.exit(unlink(no_neighbor_path), add = TRUE)
  no_neighbors <- withCallingHandlers(
    recommend_for_user("u1", matrix_path = no_neighbor_path),
    warning = function(condition) invokeRestart("muffleWarning")
  )
  stopifnot(nrow(no_neighbors) == 0L)
})

real_matrix <- readRDS("data/processed/user_game_log1p_matrix.rds")
counts <- Matrix::rowSums(real_matrix != 0)
eligible_users <- names(sort(counts[counts >= 2], decreasing = TRUE))[1:5]

for (user in eligible_users) {
  recommendations <- recommend_for_user(user, top_n = 10)
  target_games <- colnames(real_matrix)[
    as.vector(real_matrix[match(user, rownames(real_matrix)), ] != 0)
  ]
  stopifnot(
    nrow(recommendations) <= 10L,
    !any(recommendations$recommended_game %in% target_games),
    identical(recommendations$rank, seq_len(nrow(recommendations))),
    all(recommendations$neighbor_support >= 1L),
    all(recommendations$target_history_count >= 2L),
    all(recommendations$positive_neighbor_count <= 20L)
  )
}

cat("User-to-item recommender tests passed.\n")
