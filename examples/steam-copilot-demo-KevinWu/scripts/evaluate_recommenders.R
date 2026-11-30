# Random historical-interaction holdout evaluation for both recommenders.
# Run from the project root with:
#   Rscript scripts/evaluate_recommenders.R

run_recommender_evaluation <- function() {
  set.seed(42)

  interaction_path <- file.path(
    "data",
    "processed",
    "user_game_interactions.csv"
  )
  if (!file.exists(interaction_path)) {
    stop(
      "Prepared interactions are missing. Run scripts/prepare_data.R first.",
      call. = FALSE
    )
  }
  interactions <- read.csv(
    interaction_path,
    colClasses = c("character", "character", "numeric", "numeric"),
    stringsAsFactors = FALSE
  )
  if (nrow(interactions) == 0L ||
      anyNA(interactions[c("user_id", "game_name", "playtime", "log1p_playtime")])) {
    stop("Prepared interactions are empty or contain missing values.",
         call. = FALSE)
  }

  observed_counts <- table(interactions$user_id)
  eligible_users <- sort(names(observed_counts[observed_counts >= 5L]))
  if (length(eligible_users) == 0L) {
    stop("No users have at least five observed games.", call. = FALSE)
  }
  sampled_users <- sample(
    eligible_users,
    min(300L, length(eligible_users)),
    replace = FALSE
  )

  split_one_user <- function(user_id) {
    games <- sort(interactions$game_name[interactions$user_id == user_id])
    test_count <- min(
      length(games) - 2L,
      max(1L, as.integer(round(0.20 * length(games))))
    )
    test_games <- sample(games, test_count, replace = FALSE)
    list(
      assignments = data.frame(
        user_id = user_id,
        game_name = games,
        split = ifelse(games %in% test_games, "test", "train"),
        stringsAsFactors = FALSE
      ),
      summary = data.frame(
        user_id = user_id,
        observed_game_count = length(games),
        train_game_count = length(games) - test_count,
        test_game_count = test_count,
        stringsAsFactors = FALSE
      )
    )
  }
  user_splits <- lapply(sampled_users, split_one_user)
  split_assignments <- do.call(
    rbind,
    lapply(user_splits, `[[`, "assignments")
  )
  user_summary <- do.call(rbind, lapply(user_splits, `[[`, "summary"))
  row.names(split_assignments) <- NULL
  row.names(user_summary) <- NULL

  sampled_training_pairs <- split_assignments[
    split_assignments$split == "train",
    c("user_id", "game_name"),
    drop = FALSE
  ]
  sampled_training <- merge(
    interactions,
    sampled_training_pairs,
    by = c("user_id", "game_name"),
    all = FALSE,
    sort = FALSE
  )
  unsampled_training <- interactions[
    !interactions$user_id %in% sampled_users,
    ,
    drop = FALSE
  ]
  training_interactions <- rbind(unsampled_training, sampled_training)
  training_interactions <- training_interactions[
    order(training_interactions$user_id, training_interactions$game_name),
    ,
    drop = FALSE
  ]

  heldout_pairs <- split_assignments[
    split_assignments$split == "test",
    c("user_id", "game_name"),
    drop = FALSE
  ]
  leaked_pairs <- merge(
    heldout_pairs,
    training_interactions[c("user_id", "game_name")],
    by = c("user_id", "game_name"),
    all = FALSE,
    sort = FALSE
  )
  if (nrow(leaked_pairs) > 0L) {
    stop("A held-out user-game interaction leaked into training.",
         call. = FALSE)
  }

  training_users <- sort(unique(training_interactions$user_id))
  training_games <- sort(unique(training_interactions$game_name))
  training_matrix <- Matrix::sparseMatrix(
    i = match(training_interactions$user_id, training_users),
    j = match(training_interactions$game_name, training_games),
    x = training_interactions$log1p_playtime,
    dims = c(length(training_users), length(training_games)),
    dimnames = list(training_users, training_games)
  )
  if (Matrix::nnzero(training_matrix) != nrow(training_interactions)) {
    stop("Training matrix does not match the retained interactions.",
         call. = FALSE)
  }

  matrix_path <- tempfile(fileext = ".rds")
  on.exit(unlink(matrix_path), add = TRUE)
  saveRDS(training_matrix, matrix_path)

  training_support <- as.numeric(Matrix::colSums(training_matrix != 0))
  names(training_support) <- colnames(training_matrix)
  item_seed_by_user <- setNames(
    rep(NA_character_, length(sampled_users)),
    sampled_users
  )
  for (user_id in sampled_users) {
    retained_games <- sort(
      split_assignments$game_name[
        split_assignments$user_id == user_id &
          split_assignments$split == "train"
      ]
    )
    supported_seeds <- retained_games[
      training_support[retained_games] >= 2L
    ]
    if (length(supported_seeds) > 0L) {
      item_seed_by_user[user_id] <- sample(supported_seeds, 1L)
    }
  }

  capture_warnings <- function(expression) {
    captured <- character()
    value <- withCallingHandlers(
      expression,
      warning = function(condition) {
        captured <<- c(captured, conditionMessage(condition))
        invokeRestart("muffleWarning")
      }
    )
    list(value = value, warnings = captured)
  }
  user_predictions <- setNames(vector("list", length(sampled_users)),
                               sampled_users)
  for (user_id in sampled_users) {
    prediction <- tryCatch(
      capture_warnings(
        recommend_games_for_user(
          user_id,
          top_n = 10L,
          k = 20L,
          matrix_path = matrix_path
        )
      ),
      error = function(condition) {
        if (grepl(
          "No similar users with shared play history",
          conditionMessage(condition),
          fixed = TRUE
        )) {
          return(list(value = NULL, warnings = character()))
        }
        stop(condition)
      }
    )
    user_predictions[[user_id]] <- prediction
  }
  user_model_eligible <- vapply(
    user_predictions,
    function(prediction) !is.null(prediction$value),
    logical(1)
  )
  names(user_model_eligible) <- sampled_users
  item_seed_eligible <- !is.na(item_seed_by_user)
  evaluation_eligible <- item_seed_eligible & user_model_eligible
  evaluation_users <- sampled_users[evaluation_eligible]
  if (length(evaluation_users) == 0L) {
    stop("No sampled users are eligible for both recommendation models.",
         call. = FALSE)
  }

  eligibility_reason <- vapply(sampled_users, function(user_id) {
    reasons <- character()
    if (!item_seed_eligible[user_id]) {
      reasons <- c(reasons, "no retained game has minimum item support")
    }
    if (!user_model_eligible[user_id]) {
      reasons <- c(reasons, "no positively similar user")
    }
    if (length(reasons) == 0L) "eligible" else paste(reasons, collapse = "; ")
  }, character(1))
  user_summary$item_seed_game <- unname(item_seed_by_user[user_summary$user_id])
  user_summary$item_seed_eligible <-
    unname(item_seed_eligible[user_summary$user_id])
  user_summary$user_model_eligible <-
    unname(user_model_eligible[user_summary$user_id])
  user_summary$evaluation_eligible <-
    unname(evaluation_eligible[user_summary$user_id])
  user_summary$eligibility_reason <-
    unname(eligibility_reason[user_summary$user_id])

  split_assignments$item_seed_game <-
    unname(item_seed_by_user[split_assignments$user_id])
  split_assignments$item_seed_eligible <-
    unname(item_seed_eligible[split_assignments$user_id])
  split_assignments$user_model_eligible <-
    unname(user_model_eligible[split_assignments$user_id])
  split_assignments$evaluation_eligible <-
    unname(evaluation_eligible[split_assignments$user_id])
  split_assignments$eligibility_reason <-
    unname(eligibility_reason[split_assignments$user_id])

  training_catalog <- colnames(training_matrix)
  metric_rows <- list()
  recommendation_rows <- list()
  metric_index <- 0L
  recommendation_index <- 0L

  add_recommendations <- function(
    model,
    user_id,
    seed_game,
    games,
    scores,
    support_counts,
    support_type,
    retrieved_ranks = seq_along(games),
    neighbors_used = rep(NA_integer_, length(games))
  ) {
    if (length(games) == 0L) {
      return(data.frame(
        model = character(),
        user_id = character(),
        seed_game = character(),
        rank = integer(),
        retrieved_rank = integer(),
        recommended_game = character(),
        score = numeric(),
        support_count = integer(),
        support_type = character(),
        neighbors_used = integer(),
        stringsAsFactors = FALSE
      ))
    }
    data.frame(
      model = rep(model, length(games)),
      user_id = rep(user_id, length(games)),
      seed_game = rep(seed_game, length(games)),
      rank = seq_along(games),
      retrieved_rank = as.integer(retrieved_ranks),
      recommended_game = games,
      score = as.numeric(scores),
      support_count = as.integer(support_counts),
      support_type = rep(support_type, length(games)),
      neighbors_used = as.integer(neighbors_used),
      stringsAsFactors = FALSE
    )
  }

  evaluate_list <- function(
    model,
    user_id,
    seed_game,
    recommendations,
    test_games,
    retained_games,
    warning_text,
    neighbors_used = NA_integer_
  ) {
    recommended_games <- recommendations$recommended_game
    if (length(recommended_games) > 10L ||
        anyDuplicated(recommended_games) ||
        any(recommended_games %in% retained_games) ||
        any(!recommended_games %in% training_catalog)) {
      stop("A recommendation list failed candidate or rank checks.",
           call. = FALSE)
    }
    if (length(test_games) == 0L) {
      stop("An evaluated user has no held-out games.", call. = FALSE)
    }

    relevant <- recommended_games %in% test_games
    hits <- sum(relevant)
    dcg <- if (length(relevant) == 0L) {
      0
    } else {
      sum(relevant / log2(seq_along(relevant) + 1))
    }
    ideal_count <- min(10L, length(test_games))
    ideal_dcg <- sum(1 / log2(seq_len(ideal_count) + 1))
    cold_test_games <- test_games[!test_games %in% training_catalog]

    metric_index <<- metric_index + 1L
    metric_rows[[metric_index]] <<- data.frame(
      model = model,
      user_id = user_id,
      seed_game = seed_game,
      heldout_game_count = length(test_games),
      heldout_games_in_training_catalog =
        sum(test_games %in% training_catalog),
      heldout_games_absent_from_training_catalog = length(cold_test_games),
      retained_games_excluded = length(retained_games),
      recommendation_count = length(recommended_games),
      hits_at_10 = hits,
      recall_at_10 = hits / length(test_games),
      ndcg_at_10 = dcg / ideal_dcg,
      short_list = length(recommended_games) < 10L,
      neighbors_used = as.integer(neighbors_used),
      warning_messages = warning_text,
      stringsAsFactors = FALSE
    )
  }

  for (user_id in evaluation_users) {
    retained_games <- split_assignments$game_name[
      split_assignments$user_id == user_id &
        split_assignments$split == "train"
    ]
    test_games <- split_assignments$game_name[
      split_assignments$user_id == user_id &
        split_assignments$split == "test"
    ]
    seed_game <- unname(item_seed_by_user[user_id])

    item_result <- capture_warnings(
      recommend_similar_games(
        seed_game,
        top_n = NULL,
        matrix_path = matrix_path
      )
    )
    item_recommendations <- item_result$value
    item_recommendations$retrieved_rank <- item_recommendations$rank
    # Apply retained-history exclusions before the shared top-10 cutoff.
    item_recommendations <- item_recommendations[
      !item_recommendations$recommended_game %in% retained_games,
      ,
      drop = FALSE
    ]
    item_recommendations <- head(item_recommendations, 10L)
    item_recommendations$rank <- seq_len(nrow(item_recommendations))

    user_result <- user_predictions[[user_id]]
    user_recommendations <- user_result$value
    popularity_order <- order(
      -training_support,
      names(training_support),
      method = "radix"
    )
    popularity_games <- names(training_support)[popularity_order]
    popularity_games <- head(
      popularity_games[!popularity_games %in% retained_games],
      10L
    )

    item_rows <- add_recommendations(
      model = "item_item_single_seed",
      user_id = user_id,
      seed_game = seed_game,
      games = item_recommendations$recommended_game,
      scores = item_recommendations$cosine_similarity,
      support_counts = item_recommendations$shared_users,
      support_type = "shared_users",
      retrieved_ranks = item_recommendations$retrieved_rank
    )
    user_neighbor_count <- attr(user_recommendations, "neighbors_used")
    user_rows <- add_recommendations(
      model = "user_item",
      user_id = user_id,
      seed_game = NA_character_,
      games = user_recommendations$recommended_game,
      scores = user_recommendations$weighted_score,
      support_counts = user_recommendations$neighbors_who_played,
      support_type = "neighbors_who_played",
      retrieved_ranks = user_recommendations$rank,
      neighbors_used = rep(user_neighbor_count, nrow(user_recommendations))
    )
    popularity_rows <- add_recommendations(
      model = "popularity",
      user_id = user_id,
      seed_game = NA_character_,
      games = popularity_games,
      scores = unname(training_support[popularity_games]),
      support_counts = unname(training_support[popularity_games]),
      support_type = "training_users"
    )
    recommendation_index <- recommendation_index + 1L
    recommendation_rows[[recommendation_index]] <- rbind(
      item_rows,
      user_rows,
      popularity_rows
    )

    evaluate_list(
      model = "item_item_single_seed",
      user_id = user_id,
      seed_game = seed_game,
      recommendations = item_recommendations,
      test_games = test_games,
      retained_games = retained_games,
      warning_text = paste(item_result$warnings, collapse = " | ")
    )
    evaluate_list(
      model = "user_item",
      user_id = user_id,
      seed_game = NA_character_,
      recommendations = user_recommendations,
      test_games = test_games,
      retained_games = retained_games,
      warning_text = paste(user_result$warnings, collapse = " | "),
      neighbors_used = user_neighbor_count
    )
    popularity_recommendations <- data.frame(
      recommended_game = popularity_games,
      stringsAsFactors = FALSE
    )
    evaluate_list(
      model = "popularity",
      user_id = user_id,
      seed_game = NA_character_,
      recommendations = popularity_recommendations,
      test_games = test_games,
      retained_games = retained_games,
      warning_text = ""
    )
  }

  per_user_metrics <- do.call(rbind, metric_rows)
  recommendation_lists <- do.call(rbind, recommendation_rows)
  row.names(per_user_metrics) <- NULL
  row.names(recommendation_lists) <- NULL

  model_names <- c("item_item_single_seed", "user_item", "popularity")
  aggregate_metrics <- do.call(rbind, lapply(model_names, function(model) {
    model_metrics <- per_user_metrics[per_user_metrics$model == model, ]
    model_recommendations <- recommendation_lists[
      recommendation_lists$model == model,
      ,
      drop = FALSE
    ]
    covered_games <- length(unique(model_recommendations$recommended_game))
    data.frame(
      model = model,
      users_evaluated = nrow(model_metrics),
      mean_recall_at_10 = mean(model_metrics$recall_at_10),
      mean_ndcg_at_10 = mean(model_metrics$ndcg_at_10),
      unique_recommended_games = covered_games,
      training_catalog_games = length(training_catalog),
      catalog_coverage = covered_games / length(training_catalog),
      users_with_short_list = sum(model_metrics$short_list),
      total_recommendations = nrow(model_recommendations),
      stringsAsFactors = FALSE
    )
  }))
  if (any(aggregate_metrics$users_evaluated != length(evaluation_users))) {
    stop("The models were not evaluated on the same user cohort.",
         call. = FALSE)
  }

  heldout_evaluated <- split_assignments[
    split_assignments$split == "test" &
      split_assignments$user_id %in% evaluation_users,
    ,
    drop = FALSE
  ]
  cold_heldout <- heldout_evaluated$game_name[
    !heldout_evaluated$game_name %in% training_catalog
  ]
  user_neighbors_short <- sum(
    per_user_metrics$model == "user_item" &
      !is.na(per_user_metrics$neighbors_used) &
      per_user_metrics$neighbors_used < 20L
  )
  summary_values <- c(
    random_seed = 42,
    users_with_at_least_5_observed_games = length(eligible_users),
    users_sampled = length(sampled_users),
    users_without_supported_retained_item_seed = sum(!item_seed_eligible),
    users_without_positive_cosine_neighbors = sum(!user_model_eligible),
    users_evaluated_by_all_models = length(evaluation_users),
    excluded_from_common_evaluation_cohort =
      length(sampled_users) - length(evaluation_users),
    training_interactions = nrow(training_interactions),
    training_users = nrow(training_matrix),
    training_catalog_games = ncol(training_matrix),
    heldout_interactions_evaluated = nrow(heldout_evaluated),
    heldout_interactions_absent_from_training_catalog = length(cold_heldout),
    unique_heldout_games_absent_from_training_catalog =
      length(unique(cold_heldout)),
    item_seed_users_with_short_lists =
      sum(per_user_metrics$model == "item_item_single_seed" &
            per_user_metrics$short_list),
    user_item_users_with_short_lists =
      sum(per_user_metrics$model == "user_item" &
            per_user_metrics$short_list),
    popularity_users_with_short_lists =
      sum(per_user_metrics$model == "popularity" &
            per_user_metrics$short_list),
    user_item_evaluations_with_fewer_than_20_neighbors =
      user_neighbors_short
  )
  cohort_summary <- data.frame(
    metric = names(summary_values),
    value = as.character(unname(summary_values)),
    stringsAsFactors = FALSE
  )

  dir.create(file.path("outputs", "tables"), recursive = TRUE,
             showWarnings = FALSE)
  dir.create(file.path("outputs", "figures"), recursive = TRUE,
             showWarnings = FALSE)
  write.csv(
    split_assignments,
    file.path("outputs", "tables", "evaluation_split_assignments.csv"),
    row.names = FALSE,
    fileEncoding = "UTF-8"
  )
  write.csv(
    user_summary,
    file.path("outputs", "tables", "evaluation_user_eligibility.csv"),
    row.names = FALSE,
    fileEncoding = "UTF-8"
  )
  write.csv(
    per_user_metrics,
    file.path("outputs", "tables", "evaluation_per_user_metrics.csv"),
    row.names = FALSE,
    fileEncoding = "UTF-8"
  )
  write.csv(
    recommendation_lists,
    file.path("outputs", "tables", "evaluation_recommendation_lists.csv"),
    row.names = FALSE,
    fileEncoding = "UTF-8"
  )
  write.csv(
    aggregate_metrics,
    file.path("outputs", "tables", "evaluation_aggregate_metrics.csv"),
    row.names = FALSE,
    fileEncoding = "UTF-8"
  )
  write.csv(
    cohort_summary,
    file.path("outputs", "tables", "evaluation_cohort_summary.csv"),
    row.names = FALSE,
    fileEncoding = "UTF-8"
  )

  model_labels <- c("Item-item\nsingle seed", "User-item", "Popularity")
  metric_values <- rbind(
    Recall = aggregate_metrics$mean_recall_at_10,
    NDCG = aggregate_metrics$mean_ndcg_at_10
  )
  grDevices::png(
    file.path("outputs", "figures", "evaluation_metrics.png"),
    width = 1100,
    height = 650,
    res = 120
  )
  graphics::par(mfrow = c(1, 2))
  graphics::barplot(
    metric_values,
    beside = TRUE,
    names.arg = model_labels,
    col = c("steelblue", "darkseagreen3"),
    ylim = c(0, max(0.05, max(metric_values) * 1.15)),
    main = "Held-out ranking quality",
    ylab = "Macro average at 10"
  )
  graphics::legend(
    "topright",
    legend = rownames(metric_values),
    fill = c("steelblue", "darkseagreen3"),
    bty = "n"
  )
  graphics::barplot(
    aggregate_metrics$catalog_coverage,
    names.arg = model_labels,
    col = "tan2",
    ylim = c(0, max(0.05, max(aggregate_metrics$catalog_coverage) * 1.15)),
    main = "Training-catalog coverage",
    ylab = "Unique recommended games / training catalog"
  )
  grDevices::dev.off()

  methodology <- c(
    "Steam collaborative-filtering evaluation",
    "",
    "This is a random historical-interaction holdout, not a temporal split and not a future-prediction evaluation.",
    "The split unit is an aggregated user-game play interaction from the prepared data.",
    sprintf(
      "Seed: 42. A random sample of up to 300 users with at least 5 observed games was evaluated."
    ),
    "For each sampled user, round(20% of observed games) were held out, with at least 2 games retained for training.",
    "All held-out interactions for sampled users were removed before constructing the training matrix; unsampled users remain in training.",
    sprintf(
      "Common evaluation cohort: %d users. Users without a retained game supported by at least 2 training users, or without any positively similar training user, are excluded from all three methods.",
      length(evaluation_users)
    ),
    "The item-item task is explicitly single-seed retrieval: one eligible game is sampled from each user's retained games using training-only item support. The evaluation requests the full supported cosine ranking, removes all retained games, then takes the first 10 remaining games. This preserves the public API's top_n = 10 default and does not change the similarity/support method. Original pre-filter retrieval ranks are saved separately.",
    "The user-item model uses its fixed default of K = 20 positive-cosine neighbors. The popularity baseline ranks games by the number of distinct training users who played them.",
    "All models and the baseline use the same evaluated users and exclude the same retained games from recommendation candidates. Similarities, item supports, neighbor profiles, and popularity counts are computed only from training interactions.",
    sprintf(
      "Held-out interactions absent from the training catalog: %d pairs across %d distinct games. These remain in every user's Recall@10 and NDCG@10 denominator, but cannot be recommended by a training-catalog model.",
      length(cold_heldout),
      length(unique(cold_heldout))
    ),
    "Recall@10 is the fraction of all held-out games retrieved in the returned list. NDCG@10 uses binary relevance and an ideal ranking formed from all held-out games, including games absent from the training catalog.",
    "Catalog coverage is the number of distinct games recommended across the evaluation cohort divided by the number of games in the training catalog. Short-list counts report users with fewer than 10 returned recommendations.",
    "Model defaults were not tuned using held-out outcomes."
  )
  writeLines(
    methodology,
    file.path("outputs", "tables", "evaluation_methodology.txt"),
    useBytes = TRUE
  )

  cat(
    "Evaluation completed for", length(evaluation_users),
    "common users. Results are in outputs/tables/ and outputs/figures/.\n"
  )
  print(aggregate_metrics, row.names = FALSE)
}

if (sys.nframe() == 0L) {
  source(file.path("scripts", "item_item_recommender.R"))
  source(file.path("scripts", "user_item_recommender.R"))
  run_recommender_evaluation()
}
