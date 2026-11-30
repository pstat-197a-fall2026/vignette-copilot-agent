# Recommend unseen games from similar Steam users.
#
# Interactive use from the project root:
#   source("scripts/user_item_recommender.R")
#   recommend_games_for_user("62990992")
#
# Command-line use from the project root:
#   Rscript scripts/user_item_recommender.R "62990992"

recommend_games_for_user <- function(
  user_id,
  top_n = 10L,
  k = 20L,
  matrix_path = file.path("data", "processed", "user_game_log1p_matrix.rds")
) {
  if (!is.character(user_id) ||
      length(user_id) != 1L ||
      is.na(user_id) ||
      !nzchar(trimws(user_id))) {
    stop("user_id must be one non-empty character identifier.", call. = FALSE)
  }
  if (!is.numeric(top_n) ||
      length(top_n) != 1L ||
      is.na(top_n) ||
      !is.finite(top_n) ||
      top_n < 1 ||
      top_n > .Machine$integer.max ||
      top_n != floor(top_n)) {
    stop("top_n must be a positive whole number.", call. = FALSE)
  }
  if (!is.numeric(k) ||
      length(k) != 1L ||
      is.na(k) ||
      !is.finite(k) ||
      k < 1 ||
      k > .Machine$integer.max ||
      k != floor(k)) {
    stop("k must be a positive whole number.", call. = FALSE)
  }
  if (!is.character(matrix_path) ||
      length(matrix_path) != 1L ||
      is.na(matrix_path) ||
      !nzchar(matrix_path) ||
      !file.exists(matrix_path)) {
    stop("The prepared interaction matrix file was not found.", call. = FALSE)
  }

  interaction_matrix <- readRDS(matrix_path)
  if (!inherits(interaction_matrix, "dgCMatrix")) {
    stop("The prepared artifact must be a sparse dgCMatrix.", call. = FALSE)
  }

  user_id <- trimws(user_id)
  user_index <- match(user_id, rownames(interaction_matrix))
  if (is.na(user_index)) {
    stop(
      sprintf("Unknown user ID '%s' in the prepared playtime matrix.", user_id),
      call. = FALSE
    )
  }

  target_vector <- interaction_matrix[user_index, , drop = FALSE]
  target_games <- which(as.numeric(Matrix::colSums(target_vector != 0)) > 0)
  if (length(target_games) < 2L) {
    stop(
      sprintf(
        "Insufficient play history for user '%s': at least two played games are required.",
        user_id
      ),
      call. = FALSE
    )
  }

  user_norms <- sqrt(as.numeric(Matrix::rowSums(interaction_matrix ^ 2)))
  dot_products <- as.numeric(interaction_matrix %*% Matrix::t(target_vector))
  similarities <- dot_products / (user_norms * user_norms[user_index])
  similarities[user_index] <- 0
  shared_games <- as.numeric(
    Matrix::rowSums(interaction_matrix[, target_games, drop = FALSE] != 0)
  )

  eligible_neighbors <- which(similarities > 0)
  if (length(eligible_neighbors) == 0L) {
    stop(
      sprintf("No similar users with shared play history were found for '%s'.",
              user_id),
      call. = FALSE
    )
  }

  neighbor_order <- order(
    -similarities[eligible_neighbors],
    -shared_games[eligible_neighbors],
    rownames(interaction_matrix)[eligible_neighbors],
    method = "radix"
  )
  neighbors <- head(
    eligible_neighbors[neighbor_order],
    as.integer(k)
  )
  if (length(neighbors) < k) {
    warning(
      sprintf(
        "Only %d similar users were available; requested %d neighbors.",
        length(neighbors),
        as.integer(k)
      ),
      call. = FALSE
    )
  }

  neighbor_matrix <- interaction_matrix[neighbors, , drop = FALSE]
  weighted_neighbors <- Matrix::Diagonal(x = similarities[neighbors]) %*%
    neighbor_matrix
  scores <- as.numeric(Matrix::colSums(weighted_neighbors))
  neighbor_game_counts <- as.numeric(Matrix::colSums(neighbor_matrix != 0))

  game_indices <- seq_len(ncol(interaction_matrix))
  candidates <- game_indices[
    scores > 0 & !(game_indices %in% target_games)
  ]
  candidate_order <- order(
    -scores[candidates],
    -neighbor_game_counts[candidates],
    colnames(interaction_matrix)[candidates],
    method = "radix"
  )
  selected <- head(candidates[candidate_order], as.integer(top_n))

  if (length(selected) < top_n) {
    warning(
      sprintf(
        "Only %d unseen games received a positive score for user '%s'; requested %d.",
        length(selected),
        user_id,
        as.integer(top_n)
      ),
      call. = FALSE
    )
  }

  recommendations <- data.frame(
    rank = seq_along(selected),
    user_id = rep(user_id, length(selected)),
    recommended_game = colnames(interaction_matrix)[selected],
    weighted_score = scores[selected],
    neighbors_who_played = as.integer(neighbor_game_counts[selected]),
    neighbors_used = rep(length(neighbors), length(selected)),
    target_games_played = rep(length(target_games), length(selected)),
    stringsAsFactors = FALSE
  )
  attr(recommendations, "neighbors_used") <- length(neighbors)
  recommendations
}

if (sys.nframe() == 0L) {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 1L) {
    stop(
      'Usage: Rscript scripts/user_item_recommender.R "Steam User ID"',
      call. = FALSE
    )
  }
  print(recommend_games_for_user(arguments[[1]]), row.names = FALSE)
}
