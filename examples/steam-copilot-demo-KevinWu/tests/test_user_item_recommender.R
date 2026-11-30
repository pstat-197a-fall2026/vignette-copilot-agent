source("scripts/user_item_recommender.R")

interaction_matrix <- readRDS(
  file.path("data", "processed", "user_game_log1p_matrix.rds")
)
test_users <- c("62990992", "11403772", "138941587")

for (user in test_users) {
  recommendations <- suppressWarnings(recommend_games_for_user(user))
  user_index <- match(user, rownames(interaction_matrix))
  played_games <- colnames(interaction_matrix)[
    as.numeric(interaction_matrix[user_index, , drop = FALSE]) > 0
  ]
  stopifnot(
    nrow(recommendations) == 10L,
    identical(recommendations$rank, seq_len(10L)),
    all(recommendations$user_id == user),
    !any(recommendations$recommended_game %in% played_games),
    all(recommendations$weighted_score > 0),
    all(diff(recommendations$weighted_score) <= 0),
    all(recommendations$neighbors_who_played > 0),
    all(recommendations$neighbors_used <= 20L)
  )
}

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

expect_error(recommend_games_for_user(62990992), "character identifier")
expect_error(recommend_games_for_user(""), "character identifier")
expect_error(recommend_games_for_user("unknown-user"), "Unknown user ID")
expect_error(recommend_games_for_user("62990992", top_n = 0), "positive whole number")
expect_error(recommend_games_for_user("62990992", k = 0), "positive whole number")

single_game_user <- rownames(interaction_matrix)[
  which(as.numeric(Matrix::rowSums(interaction_matrix != 0)) == 1L)[1]
]
expect_error(
  recommend_games_for_user(single_game_user),
  "Insufficient play history"
)

local({
  toy_path <- tempfile(fileext = ".rds")
  on.exit(unlink(toy_path), add = TRUE)
  toy_matrix <- Matrix::sparseMatrix(
    i = c(1, 1, 2, 2, 2, 3, 3, 3, 4, 4, 4),
    j = c(1, 2, 1, 2, 3, 1, 2, 3, 1, 2, 4),
    x = log1p(c(1, 1, 1, 1, 2, 2, 2, 3, 1, 1, 2)),
    dims = c(4, 4),
    dimnames = list(
      c("target", "neighbor_a", "neighbor_b", "neighbor_c"),
      c("A", "B", "C", "D")
    )
  )
  saveRDS(toy_matrix, toy_path)

  recommendation <- suppressWarnings(
    recommend_games_for_user(
      "target",
      top_n = 1L,
      k = 2L,
      matrix_path = toy_path
    )
  )
  target <- as.numeric(toy_matrix["target", c("A", "B")])
  neighbor_a <- as.numeric(toy_matrix["neighbor_a", c("A", "B", "C")])
  neighbor_b <- as.numeric(toy_matrix["neighbor_b", c("A", "B", "C")])
  similarity_a <- sum(target * neighbor_a[1:2]) /
    (sqrt(sum(target^2)) * sqrt(sum(neighbor_a^2)))
  similarity_b <- sum(target * neighbor_b[1:2]) /
    (sqrt(sum(target^2)) * sqrt(sum(neighbor_b^2)))
  expected_score <- similarity_a * toy_matrix["neighbor_a", "C"] +
    similarity_b * toy_matrix["neighbor_b", "C"]

  stopifnot(
    nrow(recommendation) == 1L,
    recommendation$recommended_game == "C",
    recommendation$neighbors_who_played == 2L,
    isTRUE(all.equal(
      recommendation$weighted_score,
      as.numeric(expected_score),
      tolerance = 1e-12
    ))
  )
})

cat("User-to-item recommender tests passed.\n")
