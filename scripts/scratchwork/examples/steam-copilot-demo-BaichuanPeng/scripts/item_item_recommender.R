# Item-to-item cosine collaborative filtering.
#
# Run from this example directory:
#   Rscript scripts/item_item_recommender.R --game "Dota 2"

recommend_similar_games <- function(
  game,
  top_n = 10,
  exclude_games = character(),
  matrix_path = "data/processed/user_game_log1p_matrix.rds"
) {
  if (!is.character(game) || length(game) != 1L || is.na(game) ||
      !nzchar(trimws(game))) {
    stop("game must be a single non-empty game name.")
  }
  if (!is.null(top_n) &&
      (!is.numeric(top_n) || length(top_n) != 1L ||
       is.na(top_n) || !is.finite(top_n) ||
       top_n != floor(top_n) || top_n < 1)) {
    stop("top_n must be NULL or a positive whole number.")
  }
  if (!is.character(exclude_games)) {
    stop("exclude_games must be a character vector.")
  }

  if (!file.exists(matrix_path)) {
    stop("Prepared interaction matrix not found: ", matrix_path)
  }
  if (!requireNamespace("Matrix", quietly = TRUE)) {
    stop("The Matrix package is required.")
  }

  matrix <- readRDS(matrix_path)
  if (!inherits(matrix, "sparseMatrix")) {
    stop("matrix_path must contain a Matrix sparse matrix.")
  }

  game <- trimws(game)
  exclude_games <- unique(trimws(exclude_games[nzchar(trimws(exclude_games))]))

  if (!game %in% colnames(matrix)) {
    stop("Unknown game: ", game)
  }

  game_index <- match(game, colnames(matrix))
  seed_support <- sum(matrix[, game_index] != 0)
  if (seed_support < 2L) {
    stop("Insufficient play history for game: ", game,
         " (", seed_support, " player)")
  }

  seed_vector <- matrix[, game_index]
  dot_products <- as.vector(Matrix::crossprod(matrix, seed_vector))
  norms <- sqrt(as.numeric(Matrix::colSums(matrix * matrix)))
  seed_norm <- norms[game_index]
  similarities <- rep(0, ncol(matrix))
  positive_norms <- norms > 0 & seed_norm > 0
  similarities[positive_norms] <-
    dot_products[positive_norms] /
    (norms[positive_norms] * seed_norm)

  support <- as.integer(as.vector(
    Matrix::crossprod(matrix != 0, seed_vector != 0)
  ))

  excluded <- rep(FALSE, ncol(matrix))
  excluded[c(game_index)] <- TRUE
  if (length(exclude_games) > 0L) {
    excluded <- excluded | colnames(matrix) %in% exclude_games
  }

  eligible <- !excluded &
    support >= 2L &
    is.finite(similarities) &
    similarities > 0

  candidate_names <- colnames(matrix)[eligible]
  candidate_scores <- similarities[eligible]
  candidate_support <- support[eligible]

  if (length(candidate_names) == 0L) {
    warning("Only 0 games meet cosine and minimum-support criteria.")
    return(data.frame(
      rank = integer(),
      recommended_game = character(),
      cosine_similarity = numeric(),
      shared_users = integer(),
      seed_game = character(),
      stringsAsFactors = FALSE
    ))
  }

  ordered <- order(-candidate_scores, candidate_names, method = "radix")
  candidate_names <- candidate_names[ordered]
  candidate_scores <- candidate_scores[ordered]
  candidate_support <- candidate_support[ordered]

  if (!is.null(top_n) && length(candidate_names) > top_n) {
    candidate_names <- head(candidate_names, top_n)
    candidate_scores <- head(candidate_scores, top_n)
    candidate_support <- head(candidate_support, top_n)
  }

  data.frame(
    rank = seq_along(candidate_names),
    recommended_game = candidate_names,
    cosine_similarity = as.numeric(candidate_scores),
    shared_users = as.integer(candidate_support),
    seed_game = rep(game, length(candidate_names)),
    stringsAsFactors = FALSE
  )
}

parse_item_arguments <- function(arguments) {
  values <- list(game = NULL, top_n = 10, exclude = character())

  if (length(arguments) == 0L) {
    return(values)
  }

  index <- 1L
  while (index <= length(arguments)) {
    argument <- arguments[index]
    if (argument %in% c("--game", "-g")) {
      if (index == length(arguments)) {
        stop("--game requires a value.")
      }
      values$game <- arguments[index + 1L]
      index <- index + 2L
    } else if (argument %in% c("--top-n", "--top_n", "-n")) {
      if (index == length(arguments)) {
        stop("--top-n requires a value.")
      }
      values$top_n <- suppressWarnings(
        as.numeric(trimws(arguments[index + 1L]))
      )
      index <- index + 2L
    } else if (argument %in% c("--exclude", "-x")) {
      if (index == length(arguments)) {
        stop("--exclude requires a comma-separated value.")
      }
      values$exclude <- strsplit(arguments[index + 1L], ",", fixed = TRUE)[[1]]
      index <- index + 2L
    } else if (argument %in% c("--full", "-a")) {
      values$top_n <- NULL
      index <- index + 1L
    } else if (argument %in% c("--help", "-h")) {
      cat(
        "Usage: Rscript scripts/item_item_recommender.R ",
        "--game \"Game Name\" [--top-n 10 | --full] ",
        "[--exclude \"Game A,Game B\"]\n",
        sep = ""
      )
      quit(save = "no", status = 0)
    } else {
      stop("Unknown argument: ", argument)
    }
  }

  values
}

if (sys.nframe() == 0L) {
  arguments <- parse_item_arguments(commandArgs(trailingOnly = TRUE))
  if (is.null(arguments$game)) {
    stop("A --game value is required. Use --help for usage.")
  }
  recommendations <- recommend_similar_games(
    arguments$game,
    top_n = arguments$top_n,
    exclude_games = arguments$exclude
  )
  print(recommendations, row.names = FALSE)
}
