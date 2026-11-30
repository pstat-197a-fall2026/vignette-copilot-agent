source("scripts/evaluate_recommenders.R")

local({
  empty_metrics <- metric_for_ranking(character(), c("AbsentFromCatalog"))
  stopifnot(
    empty_metrics$hits == 0L,
    empty_metrics$recall == 0,
    empty_metrics$precision == 0,
    empty_metrics$ndcg == 0,
    empty_metrics$empty,
    empty_metrics$short
  )

  absent_metrics <- metric_for_ranking(
    c("OtherCandidate"),
    c("AbsentFromCatalog")
  )
  stopifnot(
    absent_metrics$hits == 0L,
    isTRUE(all.equal(absent_metrics$recall, 0, tolerance = 1e-12)),
    isTRUE(all.equal(absent_metrics$ndcg, 0, tolerance = 1e-12))
  )

  metrics <- metric_for_ranking(
    c("A", "B"),
    c("A", "C")
  )
  stopifnot(
    metrics$hits == 1L,
    isTRUE(all.equal(metrics$recall, 0.5, tolerance = 1e-12)),
    isTRUE(all.equal(metrics$precision, 0.1, tolerance = 1e-12)),
    isTRUE(all.equal(
      metrics$ndcg,
      1 / (1 + 1 / log2(3)),
      tolerance = 1e-12
    )),
    metrics$list_length == 2L,
    !metrics$empty,
    metrics$short
  )

  interactions <- do.call(rbind, lapply(seq_len(6), function(i) {
    games <- paste0("G", 1:5)
    data.frame(
      user_id = rep(paste0("u", i), 5),
      game_name = games,
      playtime = rep(1, 5),
      log1p_playtime = rep(log1p(1), 5),
      stringsAsFactors = FALSE
    )
  }))

  split <- build_holdout_split(
    interactions,
    seed = 42,
    sample_count = 6
  )
  holdout_keys <- paste(
    split$split$user_id,
    split$split$game_name,
    sep = "\037"
  )
  train_keys <- paste(
    split$train$user_id,
    split$train$game_name,
    sep = "\037"
  )
  stopifnot(
    length(split$sampled_users) == 6L,
    nrow(split$split) == 6L,
    length(intersect(holdout_keys, train_keys)) == 0L
  )

  for (user_id in split$sampled_users) {
    heldout_count <- sum(split$split$user_id == user_id)
    train_count <- sum(split$train$user_id == user_id)
    stopifnot(
      heldout_count >= 1L,
      train_count >= 2L,
      heldout_count + train_count == 5L
    )
  }

  train_data <- build_sparse_matrix(split$train)
  popularity <- rank_popularity(
    train_data$matrix,
    split$train,
    "u1",
    top_n = 10
  )
  if (nrow(train_data$matrix) >= 1L) {
    target_seen <- colnames(train_data$matrix)[
      as.vector(train_data$matrix["u1", ] != 0)
    ]
    stopifnot(
      !any(popularity %in% target_seen),
      length(popularity) <= 10L,
      identical(popularity, setdiff(
        colnames(train_data$matrix),
        target_seen
      )[seq_len(min(10, ncol(train_data$matrix) - length(target_seen)))])
    )
  }
})

local({
  cohort_interactions <- do.call(rbind, lapply(seq_len(300), function(i) {
    data.frame(
      user_id = rep(paste0("u", i), 5),
      game_name = paste0("u", i, "_G", 1:5),
      playtime = rep(1, 5),
      log1p_playtime = rep(log1p(1), 5),
      stringsAsFactors = FALSE
    )
  }))
  cohort_result <- evaluate_split(
    cohort_interactions,
    seed = 42,
    sample_count = 300
  )
  stopifnot(
    length(cohort_result$split_data$sampled_users) == 300L,
    nrow(cohort_result$per_user) == 900L,
    length(unique(cohort_result$per_user$user_id[
      cohort_result$per_user$model == "item"
    ])) == 300L,
    all(cohort_result$per_user$list_length[
      cohort_result$per_user$model == "item"
    ] == 0L),
    all(cohort_result$per_user$recall_at_10[
      cohort_result$per_user$model == "item"
    ] == 0),
    cohort_result$aggregate$sampled_users[
      cohort_result$aggregate$model == "item"
    ] == 300L,
    cohort_result$aggregate$unsupported_heldout_count[
      cohort_result$aggregate$model == "item"
    ] == 300L
  )
})

real_interactions <- read.csv(
  "data/processed/user_game_interactions.csv",
  colClasses = c(
    user_id = "character",
    game_name = "character",
    playtime = "numeric",
    log1p_playtime = "numeric"
  ),
  stringsAsFactors = FALSE
)
holdout <- build_holdout_split(
  transform(
    real_interactions,
    playtime = playtime,
    log1p_playtime = log1p_playtime
  ),
  seed = 42,
  sample_count = 300
)
stopifnot(
  length(holdout$sampled_users) == 300L,
  nrow(holdout$split) >= 300L,
  length(unique(holdout$split$user_id)) == 300L,
  length(intersect(
    paste(
      holdout$split$user_id,
      holdout$split$game_name,
      sep = "\037"
    ),
    paste(
      holdout$train$user_id,
      holdout$train$game_name,
      sep = "\037"
    )
  )) == 0L
)

source("scripts/item_item_recommender.R")
source("scripts/user_item_recommender.R")
train_matrix_data <- build_sparse_matrix(holdout$train)
train_matrix_path <- tempfile(fileext = ".rds")
saveRDS(train_matrix_data$matrix, train_matrix_path)
on.exit(unlink(train_matrix_path), add = TRUE)
parity_user <- holdout$sampled_users[1]
target_seen <- colnames(train_matrix_data$matrix)[
  as.vector(
    train_matrix_data$matrix[
      match(parity_user, rownames(train_matrix_data$matrix)),
    ] != 0
  )
]
target_history <- holdout$train[
  holdout$train$user_id == parity_user,
  c("game_name", "log1p_playtime"),
  drop = FALSE
]
target_history <- target_history[
  order(-target_history$log1p_playtime, target_history$game_name,
        method = "radix"),
  ,
  drop = FALSE
]
public_item <- recommend_similar_games(
  target_history$game_name[1],
  top_n = 10,
  exclude_games = target_seen,
  matrix_path = train_matrix_path
)
ranked_item <- rank_item(
  train_matrix_data$matrix,
  holdout$train,
  parity_user,
  top_n = 10
)
stopifnot(
  identical(
    ranked_item,
    public_item$recommended_game
  )
)
public_user <- recommend_for_user(
  parity_user,
  top_n = 10,
  matrix_path = train_matrix_path
)
ranked_user <- rank_user(
  train_matrix_data$matrix,
  parity_user,
  top_n = 10,
  neighbor_limit = 20
)
stopifnot(
  identical(ranked_user, public_user$recommended_game)
)

cat("Evaluation and holdout tests passed.\n")
