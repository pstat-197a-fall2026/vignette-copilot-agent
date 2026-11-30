# User-to-item cosine collaborative filtering.
#
# Run from this example directory:
#   Rscript scripts/user_item_recommender.R --user "62990992"

recommend_for_user <- function(
  user_id,
  top_n = 10,
  matrix_path = "data/processed/user_game_log1p_matrix.rds"
) {
  if (!is.character(user_id) || length(user_id) != 1L ||
      is.na(user_id) || !nzchar(trimws(user_id))) {
    stop("user_id must be a single non-empty user ID.")
  }
  if (!is.numeric(top_n) || length(top_n) != 1L || is.na(top_n) ||
      !is.finite(top_n) || top_n != floor(top_n) || top_n < 1) {
    stop("top_n must be a positive whole number.")
  }
  if (!requireNamespace("Matrix", quietly = TRUE)) {
    stop("The Matrix package is required.")
  }
  if (!file.exists(matrix_path)) {
    stop("Prepared interaction matrix not found: ", matrix_path)
  }

  matrix <- readRDS(matrix_path)
  if (!inherits(matrix, "sparseMatrix")) {
    stop("matrix_path must contain a Matrix sparse matrix.")
  }

  user_id <- trimws(user_id)
  if (!user_id %in% rownames(matrix)) {
    stop("Unknown user: ", user_id)
  }

  user_index <- match(user_id, rownames(matrix))
  target_history <- sum(matrix[user_index, ] != 0)
  if (target_history < 2L) {
    stop("Insufficient play history for user: ", user_id,
         " (", target_history, " game)")
  }

  target_vector <- matrix[user_index, , drop = FALSE]
  dot_products <- as.vector(Matrix::tcrossprod(matrix, target_vector))
  norms <- sqrt(as.numeric(Matrix::rowSums(matrix * matrix)))
  target_norm <- norms[user_index]
  similarities <- rep(0, nrow(matrix))
  positive_norms <- norms > 0 & target_norm > 0
  similarities[positive_norms] <-
    dot_products[positive_norms] /
    (norms[positive_norms] * target_norm)

  similarities[user_index] <- 0
  neighbor_indices <- which(similarities > 0)
  neighbor_count <- length(neighbor_indices)

  if (neighbor_count == 0L) {
    warning("Only 0 positive-similarity neighbors were found.")
    return(data.frame(
      rank = integer(),
      recommended_game = character(),
      weighted_score = numeric(),
      neighbor_support = integer(),
      target_history_count = integer(),
      positive_neighbor_count = integer(),
      target_user = character(),
      stringsAsFactors = FALSE
    ))
  }

  neighbor_order <- order(
    -similarities[neighbor_indices],
    rownames(matrix)[neighbor_indices],
    method = "radix"
  )
  neighbor_indices <- head(
    neighbor_indices[neighbor_order],
    20
  )
  neighbor_scores <- similarities[neighbor_indices]
  neighbor_matrix <- matrix[neighbor_indices, , drop = FALSE]

  weighted_scores <- as.numeric(neighbor_scores %*% neighbor_matrix)
  neighbor_support <- as.integer(
    Matrix::colSums(neighbor_matrix != 0)
  )

  target_games <- as.vector(target_vector != 0)
  eligible <- !target_games & neighbor_support > 0

  candidate_names <- colnames(matrix)[eligible]
  candidate_scores <- weighted_scores[eligible]
  candidate_support <- neighbor_support[eligible]

  if (length(candidate_names) == 0L) {
    warning("Only 0 unseen games had positive weighted scores.")
    return(data.frame(
      rank = integer(),
      recommended_game = character(),
      weighted_score = numeric(),
      neighbor_support = integer(),
      target_history_count = integer(),
      positive_neighbor_count = integer(),
      target_user = character(),
      stringsAsFactors = FALSE
    ))
  }

  candidate_order <- order(
    -candidate_scores,
    candidate_names,
    method = "radix"
  )
  candidate_names <- candidate_names[candidate_order]
  candidate_scores <- candidate_scores[candidate_order]
  candidate_support <- candidate_support[candidate_order]

  if (length(candidate_names) > top_n) {
    candidate_names <- head(candidate_names, top_n)
    candidate_scores <- head(candidate_scores, top_n)
    candidate_support <- head(candidate_support, top_n)
  }

  data.frame(
    rank = seq_along(candidate_names),
    recommended_game = candidate_names,
    weighted_score = as.numeric(candidate_scores),
    neighbor_support = as.integer(candidate_support),
    target_history_count = rep(target_history, length(candidate_names)),
    positive_neighbor_count = rep(
      length(neighbor_indices),
      length(candidate_names)
    ),
    target_user = rep(user_id, length(candidate_names)),
    stringsAsFactors = FALSE
  )
}

parse_user_arguments <- function(arguments) {
  values <- list(user_id = NULL, top_n = 10)
  index <- 1L

  while (index <= length(arguments)) {
    argument <- arguments[index]
    if (argument %in% c("--user", "-u")) {
      if (index == length(arguments)) {
        stop("--user requires a value.")
      }
      values$user_id <- arguments[index + 1L]
      index <- index + 2L
    } else if (argument %in% c("--top-n", "--top_n", "-n")) {
      if (index == length(arguments)) {
        stop("--top-n requires a value.")
      }
      values$top_n <- suppressWarnings(
        as.numeric(trimws(arguments[index + 1L]))
      )
      index <- index + 2L
    } else if (argument %in% c("--help", "-h")) {
      cat(
        "Usage: Rscript scripts/user_item_recommender.R ",
        "--user \"USER_ID\" [--top-n 10]\n",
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
  arguments <- parse_user_arguments(commandArgs(trailingOnly = TRUE))
  if (is.null(arguments$user_id)) {
    stop("A --user value is required. Use --help for usage.")
  }
  recommendations <- recommend_for_user(
    arguments$user_id,
    top_n = arguments$top_n
  )
  print(recommendations, row.names = FALSE)
}
