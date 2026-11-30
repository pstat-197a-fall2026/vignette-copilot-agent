# Recommend games with similar playtime patterns.
#
# Interactive use from the project root:
#   source("scripts/item_item_recommender.R")
#   recommend_similar_games("The Elder Scrolls V Skyrim")
#
# Command-line use from the project root:
#   Rscript scripts/item_item_recommender.R "The Elder Scrolls V Skyrim"

recommend_similar_games <- function(
  game_name,
  top_n = 10L,
  matrix_path = file.path("data", "processed", "user_game_log1p_matrix.rds")
) {
  if (!is.character(game_name) ||
      length(game_name) != 1L ||
      is.na(game_name) ||
      !nzchar(trimws(game_name))) {
    stop("game_name must be one non-empty game name.", call. = FALSE)
  }
  if (!is.null(top_n) &&
      (!is.numeric(top_n) ||
       length(top_n) != 1L ||
       is.na(top_n) ||
       !is.finite(top_n) ||
       top_n < 1 ||
       top_n > .Machine$integer.max ||
       top_n != floor(top_n))) {
    stop("top_n must be a positive whole number.", call. = FALSE)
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
    stop(
      "The prepared artifact must be a numeric sparse dgCMatrix.",
      call. = FALSE
    )
  }
  if (is.null(rownames(interaction_matrix)) ||
      is.null(colnames(interaction_matrix)) ||
      anyNA(rownames(interaction_matrix)) ||
      anyNA(colnames(interaction_matrix)) ||
      any(!nzchar(rownames(interaction_matrix))) ||
      any(!nzchar(colnames(interaction_matrix))) ||
      anyDuplicated(rownames(interaction_matrix)) ||
      anyDuplicated(colnames(interaction_matrix))) {
    stop("The prepared matrix must have unique, non-empty user and game names.",
         call. = FALSE)
  }
  if (any(!is.finite(interaction_matrix@x)) ||
      any(interaction_matrix@x <= 0)) {
    stop("The prepared matrix must contain finite, positive playtime values.",
         call. = FALSE)
  }

  game_name <- trimws(game_name)
  game_index <- match(game_name, colnames(interaction_matrix))
  if (is.na(game_index)) {
    stop(
      sprintf(
        "Unknown game '%s': it is not present in the prepared playtime matrix.",
        game_name
      ),
      call. = FALSE
    )
  }

  # Two users is the minimum history/support for an item similarity result.
  minimum_shared_users <- 2L
  game_user_counts <- as.numeric(Matrix::colSums(interaction_matrix != 0))
  input_game_users <- game_user_counts[game_index]
  if (input_game_users < minimum_shared_users) {
    stop(
      sprintf(
        "Insufficient play history for '%s': it has %d distinct users; at least %d are required.",
        game_name,
        input_game_users,
        minimum_shared_users
      ),
      call. = FALSE
    )
  }

  game_norms <- sqrt(as.numeric(Matrix::colSums(interaction_matrix ^ 2)))
  if (any(!is.finite(game_norms)) || any(game_norms <= 0)) {
    stop("The prepared matrix contains a game with an invalid playtime norm.",
         call. = FALSE)
  }

  input_vector <- interaction_matrix[, game_index, drop = FALSE]
  dot_products <- as.numeric(crossprod(interaction_matrix, input_vector))
  similarities <- dot_products / (game_norms * game_norms[game_index])
  if (any(!is.finite(similarities)) ||
      any(similarities < -1e-12 | similarities > 1 + 1e-12)) {
    stop("Cosine similarity calculation produced invalid values.",
         call. = FALSE)
  }
  similarities <- pmin(1, pmax(0, similarities))

  input_users <- which(as.numeric(Matrix::rowSums(input_vector != 0)) > 0)
  shared_users <- as.numeric(
    Matrix::colSums(interaction_matrix[input_users, , drop = FALSE] != 0)
  )

  game_indices <- seq_len(ncol(interaction_matrix))
  eligible <- game_indices != game_index &
    similarities > 0 &
    shared_users >= minimum_shared_users
  candidates <- game_indices[eligible]

  # Break ties by evidence count, then title, so repeated runs rank identically.
  candidate_order <- order(
    -similarities[candidates],
    -shared_users[candidates],
    colnames(interaction_matrix)[candidates],
    method = "radix"
  )
  ranked_candidates <- candidates[candidate_order]
  selected <- if (is.null(top_n)) {
    ranked_candidates
  } else {
    head(ranked_candidates, as.integer(top_n))
  }

  if (!is.null(top_n) && length(selected) < top_n) {
    warning(
      sprintf(
        "Only %d games met the minimum shared-user support for '%s'; requested %d.",
        length(selected),
        game_name,
        as.integer(top_n)
      ),
      call. = FALSE
    )
  }

  data.frame(
    rank = seq_along(selected),
    recommended_game = colnames(interaction_matrix)[selected],
    cosine_similarity = similarities[selected],
    shared_users = as.integer(shared_users[selected]),
    recommended_game_users = as.integer(game_user_counts[selected]),
    input_game_users = rep(as.integer(input_game_users), length(selected)),
    stringsAsFactors = FALSE
  )
}

if (sys.nframe() == 0L) {
  arguments <- commandArgs(trailingOnly = TRUE)
  if (length(arguments) != 1L) {
    stop(
      'Usage: Rscript scripts/item_item_recommender.R "Game Name"',
      call. = FALSE
    )
  }
  print(recommend_similar_games(arguments[[1]]), row.names = FALSE)
}
