build_holdout_split <- function(interactions, seed = 42, sample_count = 300) {
  history_counts <- table(interactions$user_id)
  eligible_ids <- sort(names(history_counts)[
    as.integer(history_counts) >= 5L
  ])
  if (length(eligible_ids) < sample_count) {
    stop("Fewer than ", sample_count, " eligible users.")
  }

  set.seed(seed)
  sampled_users <- sort(sample(eligible_ids, sample_count))

  split_rows <- list()
  for (user_id in sampled_users) {
    games <- sort(unique(interactions$game_name[
      interactions$user_id == user_id
    ]))
    n_history <- length(games)
    test_count <- max(1L, floor(0.20 * n_history))
    test_count <- min(test_count, n_history - 2L)
    held_out <- sort(sample(games, test_count))
    for (game_name in held_out) {
      split_rows[[length(split_rows) + 1L]] <- data.frame(
        user_id = user_id,
        game_name = game_name,
        stringsAsFactors = FALSE
      )
    }
  }

  split <- do.call(rbind, split_rows)
  rownames(split) <- NULL
  split$key <- paste(split$user_id, split$game_name, sep = "\037")

  interaction_key <- paste(
    interactions$user_id,
    interactions$game_name,
    sep = "\037"
  )
  train <- interactions[!interaction_key %in% split$key, , drop = FALSE]
  rownames(train) <- NULL

  list(
    split = split,
    train = train,
    sampled_users = sampled_users,
    eligible_count = length(eligible_ids)
  )
}

build_sparse_matrix <- function(interactions) {
  user_ids <- sort(unique(interactions$user_id))
  game_names <- sort(unique(interactions$game_name))
  matrix <- Matrix::sparseMatrix(
    i = match(interactions$user_id, user_ids),
    j = match(interactions$game_name, game_names),
    x = interactions$log1p_playtime,
    dims = c(length(user_ids), length(game_names)),
    dimnames = list(user_ids, game_names),
    giveCsparse = TRUE
  )
  list(matrix = matrix, user_ids = user_ids, game_names = game_names)
}

rank_popularity <- function(
  train_matrix,
  train_interactions,
  user_id,
  top_n = 10
) {
  if (!user_id %in% rownames(train_matrix)) {
    return(character())
  }
  user_index <- match(user_id, rownames(train_matrix))
  seen <- colnames(train_matrix)[
    as.vector(train_matrix[user_index, ] != 0)
  ]
  counts <- table(train_interactions$game_name)
  candidates <- setdiff(colnames(train_matrix), seen)
  if (length(candidates) == 0L) {
    return(character())
  }
  candidate_counts <- as.integer(counts[candidates])
  candidate_counts[is.na(candidate_counts)] <- 0L
  ordering <- order(-candidate_counts, candidates, method = "radix")
  head(candidates[ordering], top_n)
}

rank_item <- function(
  train_matrix,
  train_interactions,
  user_id,
  top_n = 10
) {
  if (!user_id %in% rownames(train_matrix)) {
    return(character())
  }
  user_index <- match(user_id, rownames(train_matrix))
  seen <- colnames(train_matrix)[
    as.vector(train_matrix[user_index, ] != 0)
  ]
  if (length(seen) == 0L) {
    return(character())
  }

  seed_games <- train_interactions[
    train_interactions$user_id == user_id,
    c("game_name", "log1p_playtime"),
    drop = FALSE
  ]
  seed_games <- seed_games[
    order(
      -seed_games$log1p_playtime,
      seed_games$game_name,
      method = "radix"
    ),
    ,
    drop = FALSE
  ]
  seed <- seed_games$game_name[1]
  seed_index <- match(seed, colnames(train_matrix))

  dot_products <- as.vector(
    Matrix::crossprod(train_matrix, train_matrix[, seed_index])
  )
  norms <- sqrt(as.numeric(Matrix::colSums(train_matrix * train_matrix)))
  seed_norm <- norms[seed_index]
  similarities <- rep(0, ncol(train_matrix))
  valid <- norms > 0 & seed_norm > 0
  similarities[valid] <- dot_products[valid] / (norms[valid] * seed_norm)

  support <- as.integer(as.vector(
    Matrix::crossprod(
      train_matrix != 0,
      train_matrix[, seed_index] != 0
    )
  ))
  eligible <- colnames(train_matrix) %in% setdiff(
    colnames(train_matrix),
    c(seed, seen)
  )
  eligible <- eligible & support >= 2L &
    is.finite(similarities) & similarities > 0

  candidates <- colnames(train_matrix)[eligible]
  if (length(candidates) == 0L) {
    return(character())
  }
  ordering <- order(
    -similarities[eligible],
    candidates,
    method = "radix"
  )
  head(candidates[ordering], top_n)
}

rank_user <- function(
  train_matrix,
  user_id,
  top_n = 10,
  neighbor_limit = 20
) {
  if (!user_id %in% rownames(train_matrix)) {
    return(character())
  }
  user_index <- match(user_id, rownames(train_matrix))
  target <- train_matrix[user_index, , drop = FALSE]
  if (sum(target != 0) < 2L) {
    return(character())
  }

  dot_products <- as.vector(Matrix::tcrossprod(train_matrix, target))
  norms <- sqrt(as.numeric(Matrix::rowSums(train_matrix * train_matrix)))
  target_norm <- norms[user_index]
  similarities <- rep(0, nrow(train_matrix))
  valid <- norms > 0 & target_norm > 0
  similarities[valid] <-
    dot_products[valid] / (norms[valid] * target_norm)
  similarities[user_index] <- 0

  neighbor_indices <- which(similarities > 0)
  if (length(neighbor_indices) == 0L) {
    return(character())
  }
  neighbor_order <- order(
    -similarities[neighbor_indices],
    rownames(train_matrix)[neighbor_indices],
    method = "radix"
  )
  neighbor_indices <- head(
    neighbor_indices[neighbor_order],
    neighbor_limit
  )
  neighbor_scores <- similarities[neighbor_indices]
  neighbor_matrix <- train_matrix[neighbor_indices, , drop = FALSE]
  weighted_scores <- as.numeric(neighbor_scores %*% neighbor_matrix)

  seen <- as.vector(target != 0)
  support <- as.integer(Matrix::colSums(neighbor_matrix != 0))
  eligible <- !seen & support > 0
  candidates <- colnames(train_matrix)[eligible]
  if (length(candidates) == 0L) {
    return(character())
  }
  ordering <- order(
    -weighted_scores[eligible],
    candidates,
    method = "radix"
  )
  head(candidates[ordering], top_n)
}

metric_for_ranking <- function(ranking, heldout_games) {
  unique_ranking <- unique(ranking)
  hits <- sum(unique_ranking %in% heldout_games)
  recall <- if (length(heldout_games) == 0L) {
    NA_real_
  } else {
    hits / length(heldout_games)
  }
  precision <- hits / 10
  dcg <- sum(
    ifelse(unique_ranking %in% heldout_games,
           1 / log2(seq_along(unique_ranking) + 1),
           0)
  )
  ideal_length <- min(10L, length(heldout_games))
  ideal_dcg <- sum(
    if (ideal_length == 0L) 0 else
      1 / log2(seq_len(ideal_length) + 1)
  )
  ndcg <- if (ideal_dcg == 0) 0 else dcg / ideal_dcg

  list(
    hits = hits,
    recall = recall,
    precision = precision,
    ndcg = ndcg,
    list_length = length(unique_ranking),
    empty = length(unique_ranking) == 0L,
    short = length(unique_ranking) < 10L
  )
}

evaluate_split <- function(
  interactions,
  seed = 42,
  sample_count = 300
) {
  split_data <- build_holdout_split(
    interactions,
    seed = seed,
    sample_count = sample_count
  )
  train_matrix_data <- build_sparse_matrix(split_data$train)
  train_matrix <- train_matrix_data$matrix

  per_user <- list()
  ranked_lists <- list()

  for (user_id in split_data$sampled_users) {
    heldout_games <- split_data$split$game_name[
      split_data$split$user_id == user_id
    ]
    unsupported <- sum(!heldout_games %in% colnames(train_matrix))

    popularity_ranking <- rank_popularity(
      train_matrix,
      split_data$train,
      user_id,
      top_n = 10
    )
    item_ranking <- rank_item(
      train_matrix,
      split_data$train,
      user_id,
      top_n = 10
    )
    user_ranking <- rank_user(
      train_matrix,
      user_id,
      top_n = 10,
      neighbor_limit = 20
    )

    rankings <- list(
      popularity = popularity_ranking,
      item = item_ranking,
      user = user_ranking
    )
    for (model_name in names(rankings)) {
      ranking <- rankings[[model_name]]
      for (rank in seq_along(ranking)) {
        ranked_lists[[length(ranked_lists) + 1L]] <- data.frame(
          model = model_name,
          user_id = user_id,
          rank = rank,
          game_name = ranking[rank],
          stringsAsFactors = FALSE
        )
      }
      metrics <- metric_for_ranking(ranking, heldout_games)
      per_user[[length(per_user) + 1L]] <- data.frame(
        model = model_name,
        user_id = user_id,
        heldout_count = length(heldout_games),
        unsupported_heldout_count = unsupported,
        hits = metrics$hits,
        recall_at_10 = metrics$recall,
        precision_at_10 = metrics$precision,
        ndcg_at_10 = metrics$ndcg,
        list_length = metrics$list_length,
        empty_list = metrics$empty,
        short_list = metrics$short,
        stringsAsFactors = FALSE
      )
    }
  }

  per_user <- do.call(rbind, per_user)
  ranked_lists <- if (length(ranked_lists) == 0L) {
    data.frame(
      model = character(),
      user_id = character(),
      rank = integer(),
      game_name = character(),
      stringsAsFactors = FALSE
    )
  } else {
    do.call(rbind, ranked_lists)
  }
  rownames(per_user) <- NULL
  rownames(ranked_lists) <- NULL

  aggregate_rows <- list()
  for (model_name in c("popularity", "item", "user")) {
    model_metrics <- per_user[per_user$model == model_name, , drop = FALSE]
    model_ranking <- ranked_lists[
      ranked_lists$model == model_name,
      ,
      drop = FALSE
    ]
    coverage_fraction <- if (nrow(model_ranking) == 0L) {
      0
    } else {
      length(unique(model_ranking$game_name)) /
        ncol(train_matrix)
    }
    aggregate_rows[[length(aggregate_rows) + 1L]] <- data.frame(
      model = model_name,
      sampled_users = nrow(model_metrics),
      recall_at_10 = mean(model_metrics$recall_at_10),
      precision_at_10 = mean(model_metrics$precision_at_10),
      ndcg_at_10 = mean(model_metrics$ndcg_at_10),
      catalog_coverage_fraction = coverage_fraction,
      catalog_coverage_percent = coverage_fraction * 100,
      short_list_rate = mean(model_metrics$short_list),
      empty_list_rate = mean(model_metrics$empty_list),
      unsupported_heldout_count = sum(
        model_metrics$unsupported_heldout_count
      ),
      stringsAsFactors = FALSE
    )
  }

  list(
    split_data = split_data,
    train_matrix = train_matrix,
    per_user = per_user,
    ranked_lists = ranked_lists,
    aggregate = do.call(rbind, aggregate_rows)
  )
}

run_evaluation <- function(
  interactions_path = "data/processed/user_game_interactions.csv",
  processed_dir = "data/processed",
  tables_dir = "outputs/tables",
  figures_dir = "outputs/figures"
) {
  if (!requireNamespace("Matrix", quietly = TRUE)) {
    stop("The Matrix package is required.")
  }
  interactions <- read.csv(
    interactions_path,
    colClasses = c(
      user_id = "character",
      game_name = "character",
      playtime = "numeric",
      log1p_playtime = "numeric"
    ),
    stringsAsFactors = FALSE
  )
  dir.create(processed_dir, recursive = TRUE, showWarnings = FALSE)
  dir.create(tables_dir, recursive = TRUE, showWarnings = FALSE)
  dir.create(figures_dir, recursive = TRUE, showWarnings = FALSE)

  result <- evaluate_split(
    interactions,
    seed = 42,
    sample_count = 300
  )

  split_summary <- data.frame(
    sampled_user_count = length(result$split_data$sampled_users),
    heldout_pair_count = nrow(result$split_data$split),
    eligible_user_count = result$split_data$eligible_count,
    train_pair_count = nrow(result$split_data$train),
    train_user_count = nrow(result$train_matrix),
    train_game_count = ncol(result$train_matrix),
    seed = 42,
    stringsAsFactors = FALSE
  )

  saveRDS(
    result$train_matrix,
    file.path(processed_dir, "evaluation_train_user_game_matrix.rds")
  )
  write.csv(
    result$split_data$split[
      c("user_id", "game_name")
    ],
    file.path(tables_dir, "holdout_split_manifest.csv"),
    row.names = FALSE
  )
  write.csv(
    result$per_user,
    file.path(tables_dir, "evaluation_per_user_metrics.csv"),
    row.names = FALSE
  )
  write.csv(
    result$ranked_lists,
    file.path(tables_dir, "evaluation_ranked_lists.csv"),
    row.names = FALSE
  )
  write.csv(
    result$aggregate,
    file.path(tables_dir, "evaluation_aggregate_metrics.csv"),
    row.names = FALSE
  )
  write.csv(
    split_summary,
    file.path(tables_dir, "evaluation_split_summary.csv"),
    row.names = FALSE
  )

  grDevices::png(
    file.path(figures_dir, "evaluation_metrics.png"),
    width = 1200,
    height = 700,
    res = 120
  )
  graphics::par(mfrow = c(1, 2))
  metric_names <- c("recall_at_10", "precision_at_10", "ndcg_at_10")
  metric_matrix <- as.matrix(
    result$aggregate[metric_names]
  )
  rownames(metric_matrix) <- result$aggregate$model
  graphics::barplot(
    t(metric_matrix),
    beside = TRUE,
    ylim = c(0, 1),
    col = c("steelblue", "darkseagreen3", "tan2"),
    main = "Held-out ranking metrics",
    ylab = "Metric value"
  )
  graphics::legend(
    "topright",
    legend = metric_names,
    fill = c("steelblue", "darkseagreen3", "tan2"),
    cex = 0.75
  )

  rate_matrix <- rbind(
    coverage = result$aggregate$catalog_coverage_fraction,
    short = result$aggregate$short_list_rate,
    empty = result$aggregate$empty_list_rate
  )
  colnames(rate_matrix) <- result$aggregate$model
  graphics::barplot(
    rate_matrix,
    beside = TRUE,
    ylim = c(0, 1),
    col = c("steelblue", "darkseagreen3", "tan2"),
    main = "Coverage and list rates",
    ylab = "Rate"
  )
  graphics::legend(
    "topright",
    legend = rownames(rate_matrix),
    fill = c("steelblue", "darkseagreen3", "tan2"),
    cex = 0.75
  )
  grDevices::dev.off()

  invisible(result)
}

if (sys.nframe() == 0L) {
  evaluation <- run_evaluation()
  print(evaluation$aggregate, row.names = FALSE)
  cat("Evaluation outputs written under data/processed/ and outputs/.\n")
}
