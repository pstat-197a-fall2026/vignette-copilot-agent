# Usage (from the repository root):
# source("scripts/scratchwork/examples/steam-agent-BaichuanPeng/item_to_item.R")
# steam_data <- prepare_steam_interactions(
#   "scripts/scratchwork/examples/stacy/steam-200k.csv"
# )
# recommend_similar_games("Dota 2", steam_data)$recommendations
# recommend_similar_games(
#   "Dota 2", steam_data, exclude_games = c("game already played")
# )$recommendations

prepare_steam_interactions <- function(data_path) {
  if (!requireNamespace("Matrix", quietly = TRUE)) {
    stop("Package 'Matrix' is required. Install it before preparing interactions.",
         call. = FALSE)
  }
  if (!is.character(data_path) || length(data_path) != 1L ||
      is.na(data_path) || !nzchar(data_path) || !file.exists(data_path)) {
    stop("data_path must name an existing CSV file.", call. = FALSE)
  }

  raw <- utils::read.csv(
    data_path,
    header = FALSE,
    colClasses = "character",
    stringsAsFactors = FALSE,
    check.names = FALSE,
    strip.white = FALSE,
    na.strings = character(),
    comment.char = ""
  )
  if (ncol(raw) != 5L || nrow(raw) == 0L) {
    stop("Expected a non-empty, headerless CSV with exactly five columns.",
         call. = FALSE)
  }
  names(raw) <- c("user_id", "game", "behavior", "value", "unused")

  required <- c("user_id", "game", "behavior", "value")
  invalid_text <- vapply(raw[required], function(column) {
    anyNA(column) || any(!nzchar(trimws(column)))
  }, logical(1))
  if (any(invalid_text)) {
    stop(
      sprintf("Missing or blank values in: %s.",
              paste(names(invalid_text)[invalid_text], collapse = ", ")),
      call. = FALSE
    )
  }

  raw$game <- trimws(raw$game)
  raw$value <- suppressWarnings(as.numeric(raw$value))
  if (anyNA(raw$value) || any(!is.finite(raw$value))) {
    stop("The fourth CSV column must contain finite numeric values.",
         call. = FALSE)
  }
  if (any(!raw$behavior %in% c("play", "purchase"))) {
    stop("Unexpected behavior value; expected only 'play' or 'purchase'.",
         call. = FALSE)
  }

  user_ids <- sort(unique(raw$user_id), method = "radix")
  catalog_games <- sort(unique(raw$game), method = "radix")
  plays <- raw[raw$behavior == "play" & raw$value > 0,
               c("user_id", "game", "value"), drop = FALSE]
  names(plays)[names(plays) == "value"] <- "playtime"

  if (nrow(plays) > 0L) {
    # Without timestamps, max is the agreed conservative duplicate rule.
    interactions <- stats::aggregate(
      playtime ~ user_id + game,
      data = plays,
      FUN = max
    )
    interactions$weight <- log1p(interactions$playtime)
    interactions <- interactions[
      order(interactions$user_id, interactions$game, method = "radix"),
      ,
      drop = FALSE
    ]
    game_names <- sort(unique(interactions$game), method = "radix")
    user_game_matrix <- Matrix::sparseMatrix(
      i = match(interactions$user_id, user_ids),
      j = match(interactions$game, game_names),
      x = interactions$weight,
      dims = c(length(user_ids), length(game_names)),
      dimnames = list(user_ids, game_names)
    )
  } else {
    interactions <- data.frame(
      user_id = character(),
      game = character(),
      playtime = numeric(),
      weight = numeric(),
      stringsAsFactors = FALSE
    )
    user_game_matrix <- Matrix::sparseMatrix(
      i = integer(),
      j = integer(),
      x = numeric(),
      dims = c(length(user_ids), 0L),
      dimnames = list(user_ids, character())
    )
  }

  structure(
    list(
      interactions = interactions,
      user_game_matrix = user_game_matrix,
      user_ids = user_ids,
      catalog_games = catalog_games
    ),
    class = "steam_item_data"
  )
}

recommend_similar_games <- function(game_name, prepared, top_n = 10L,
                                    exclude_games = NULL) {
  if (!is.character(game_name) || length(game_name) != 1L ||
      is.na(game_name) || !nzchar(trimws(game_name))) {
    stop("game_name must be one non-empty game name.", call. = FALSE)
  }
  if (!is.numeric(top_n) || length(top_n) != 1L || is.na(top_n) ||
      !is.finite(top_n) || top_n != as.integer(top_n) ||
      top_n < 1L || top_n > 10L) {
    stop("top_n must be a whole number from 1 to 10.", call. = FALSE)
  }
  if (!inherits(prepared, "steam_item_data")) {
    stop("prepared must come from prepare_steam_interactions().",
         call. = FALSE)
  }
  if (!is.null(exclude_games) &&
      (!is.character(exclude_games) || anyNA(exclude_games) ||
       any(!nzchar(trimws(exclude_games))))) {
    stop("exclude_games must be NULL or a character vector of game names.",
         call. = FALSE)
  }

  game_name <- trimws(game_name)
  if (!is.null(exclude_games)) {
    exclude_games <- trimws(exclude_games)
  }
  empty_recommendations <- data.frame(
    rank = integer(),
    game = character(),
    cosine_similarity = numeric(),
    shared_players = integer(),
    stringsAsFactors = FALSE
  )
  result <- function(message = NULL, recommendations = empty_recommendations) {
    list(recommendations = recommendations, message = message)
  }

  if (!game_name %in% prepared$catalog_games) {
    stop(sprintf("Unknown game name: '%s'.", game_name), call. = FALSE)
  }

  interaction_matrix <- prepared$user_game_matrix
  if (!game_name %in% colnames(interaction_matrix)) {
    return(result(sprintf(
      "No recommendations: '%s' has no positive-play evidence.",
      game_name
    )))
  }

  seed <- interaction_matrix[, game_name, drop = FALSE]
  dot_products <- as.numeric(as.matrix(
    crossprod(seed, interaction_matrix)
  ))
  column_norms <- sqrt(as.numeric(Matrix::colSums(
    interaction_matrix * interaction_matrix
  )))
  seed_norm <- column_norms[match(game_name, colnames(interaction_matrix))]
  similarities <- dot_products / (seed_norm * column_norms)

  presence <- interaction_matrix > 0
  shared_players <- as.integer(as.numeric(as.matrix(
    crossprod(presence[, game_name, drop = FALSE], presence)
  )))
  game_names <- colnames(interaction_matrix)
  eligible <- game_names != game_name &
    shared_players >= 2L &
    is.finite(similarities) &
    similarities > 0

  if (!any(eligible)) {
    return(result(sprintf(
      paste0(
        "No recommendations: no other positively played game shares ",
        "at least two players with '%s'."
      ),
      game_name
    )))
  }

  eligible <- eligible & !game_names %in% exclude_games
  if (!any(eligible)) {
    return(result(
      "No recommendations: all qualifying games were excluded."
    ))
  }

  candidate_games <- game_names[eligible]
  candidate_scores <- similarities[eligible]
  candidate_overlap <- shared_players[eligible]
  ranking <- order(-candidate_scores, candidate_games, method = "radix")
  selected <- head(ranking, as.integer(top_n))

  recommendations <- data.frame(
    rank = seq_along(selected),
    game = candidate_games[selected],
    cosine_similarity = candidate_scores[selected],
    shared_players = candidate_overlap[selected],
    stringsAsFactors = FALSE
  )
  result(recommendations = recommendations)
}
