# Usage (from the repository root):
# source("scripts/scratchwork/examples/steam-agent-BaichuanPeng/user_to_item.R")
# steam_data <- prepare_steam_interactions(
#   "scripts/scratchwork/examples/stacy/steam-200k.csv"
# )
# recommend_games_for_user("151603712", steam_data)

.item_to_item_file <- (function() {
  for (frame in rev(sys.frames())) {
    if (exists("ofile", envir = frame, inherits = FALSE)) {
      path <- get("ofile", envir = frame, inherits = FALSE)
      if (is.character(path) && length(path) == 1L &&
          !is.na(path) && nzchar(path)) {
        return(path)
      }
    }
  }
  NULL
})()
if (is.null(.item_to_item_file) || !nzchar(.item_to_item_file)) {
  stop("Source this file with source() so its sibling item_to_item.R can be found.",
       call. = FALSE)
}
source(
  file.path(dirname(normalizePath(.item_to_item_file)), "item_to_item.R"),
  local = environment()
)
rm(.item_to_item_file)

recommend_games_for_user <- function(user_id, prepared, top_n = 10L,
                                     max_neighbors = 20L) {
  if (!is.character(user_id) || length(user_id) != 1L ||
      is.na(user_id) || !nzchar(trimws(user_id))) {
    stop("user_id must be one non-empty character ID.", call. = FALSE)
  }
  if (!is.numeric(top_n) || length(top_n) != 1L || is.na(top_n) ||
      !is.finite(top_n) || top_n != as.integer(top_n) ||
      top_n < 1L || top_n > 10L) {
    stop("top_n must be a whole number from 1 to 10.", call. = FALSE)
  }
  if (!is.numeric(max_neighbors) || length(max_neighbors) != 1L ||
      is.na(max_neighbors) || !is.finite(max_neighbors) ||
      max_neighbors != as.integer(max_neighbors) ||
      max_neighbors < 1L || max_neighbors > 20L) {
    stop("max_neighbors must be a whole number from 1 to 20.",
         call. = FALSE)
  }
  if (!inherits(prepared, "steam_item_data")) {
    stop("prepared must come from prepare_steam_interactions().",
         call. = FALSE)
  }

  empty_recommendations <- data.frame(
    rank = integer(),
    game = character(),
    weighted_score = numeric(),
    supporting_users = integer(),
    stringsAsFactors = FALSE
  )
  empty_neighbors <- data.frame(
    user_id = character(),
    cosine_similarity = numeric(),
    shared_games = integer(),
    stringsAsFactors = FALSE
  )
  result <- function(message, recommendations = empty_recommendations,
                     similar_users = empty_neighbors) {
    list(
      recommendations = recommendations,
      similar_users = similar_users,
      message = message
    )
  }

  if (!user_id %in% prepared$user_ids) {
    return(result(sprintf(
      "No recommendations: user ID '%s' is not in the dataset.",
      user_id
    )))
  }

  interaction_matrix <- prepared$user_game_matrix
  target_row <- match(user_id, rownames(interaction_matrix))
  if (is.na(target_row)) {
    return(result(sprintf(
      "No recommendations: user ID '%s' has no positive-play history.",
      user_id
    )))
  }

  target_profile <- interaction_matrix[target_row, , drop = FALSE]
  target_game_count <- sum(target_profile > 0)
  if (target_game_count == 0L) {
    return(result(sprintf(
      "No recommendations: user ID '%s' has no positive-play history.",
      user_id
    )))
  }

  row_norms <- sqrt(as.numeric(Matrix::rowSums(
    interaction_matrix * interaction_matrix
  )))
  target_norm <- row_norms[target_row]
  dot_products <- as.numeric(as.matrix(
    tcrossprod(target_profile, interaction_matrix)
  ))
  similarities <- dot_products / (target_norm * row_norms)
  similar_indices <- which(
    is.finite(similarities) & similarities > 0 &
      seq_along(similarities) != target_row
  )
  if (length(similar_indices) == 0L) {
    message <- paste0(
      "No recommendations: no other user has positive cosine similarity ",
      "with this user's play history."
    )
    if (target_game_count < 2L) {
      message <- paste(message, "Limited evidence: the user has played only one game.")
    }
    return(result(message))
  }

  neighbor_order <- order(
    -similarities[similar_indices],
    rownames(interaction_matrix)[similar_indices],
    method = "radix"
  )
  neighbor_indices <- head(
    similar_indices[neighbor_order],
    as.integer(max_neighbors)
  )
  neighbor_presence <- interaction_matrix > 0
  shared_games <- as.integer(as.numeric(as.matrix(
    tcrossprod(
      neighbor_presence[target_row, , drop = FALSE],
      neighbor_presence[neighbor_indices, , drop = FALSE]
    )
  )))
  similar_users <- data.frame(
    user_id = rownames(interaction_matrix)[neighbor_indices],
    cosine_similarity = similarities[neighbor_indices],
    shared_games = shared_games,
    stringsAsFactors = FALSE
  )

  neighbor_matrix <- interaction_matrix[neighbor_indices, , drop = FALSE]
  neighbor_weights <- similarities[neighbor_indices]
  weighted_scores <- as.numeric(as.matrix(
    crossprod(neighbor_weights, neighbor_matrix)
  ))
  supporting_users <- as.integer(Matrix::colSums(neighbor_matrix > 0))
  game_names <- colnames(interaction_matrix)
  target_games <- game_names[as.logical(as.matrix(target_profile > 0))]
  eligible <- !(game_names %in% target_games) &
    is.finite(weighted_scores) &
    weighted_scores > 0

  if (!any(eligible)) {
    message <- paste0(
      "No recommendations: the similar users provide no positive-play ",
      "evidence for unplayed games."
    )
    if (target_game_count < 2L || length(neighbor_indices) < 2L) {
      message <- paste(message, "Evidence is limited.")
    }
    return(result(message, similar_users = similar_users))
  }

  candidate_games <- game_names[eligible]
  candidate_scores <- weighted_scores[eligible]
  candidate_support <- supporting_users[eligible]
  ranking <- order(-candidate_scores, candidate_games, method = "radix")
  selected <- head(ranking, as.integer(top_n))
  recommendations <- data.frame(
    rank = seq_along(selected),
    game = candidate_games[selected],
    weighted_score = candidate_scores[selected],
    supporting_users = candidate_support[selected],
    stringsAsFactors = FALSE
  )

  limited_reasons <- character()
  if (target_game_count < 2L) {
    limited_reasons <- c(
      limited_reasons,
      sprintf("the target has only %d played game", target_game_count)
    )
  }
  if (length(neighbor_indices) < 2L) {
    limited_reasons <- c(
      limited_reasons,
      sprintf("only %d positively similar user(s) were found",
              length(neighbor_indices))
    )
  }
  message <- if (length(limited_reasons)) {
    paste0("Limited evidence: ", paste(limited_reasons, collapse = "; "), ".")
  } else {
    NULL
  }
  result(message, recommendations, similar_users)
}
