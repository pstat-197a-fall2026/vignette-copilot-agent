# Prompt 5: Small Holdout Evaluation

Run the command below from the repository root. It uses the two recommender
files and keeps the split, training matrix, predictions, and bootstrap in
memory; it writes no evaluation outputs.

```sh
Rscript - <<'RS'
source("scripts/scratchwork/examples/steam-agent-BaichuanPeng/user_to_item.R")
full <- prepare_steam_interactions("scripts/scratchwork/examples/stacy/steam-200k.csv")
interactions <- full$interactions
user_games <- split(interactions$game, interactions$user_id)
eligible_users <- sort(names(user_games)[lengths(user_games) >= 5L], method = "radix")
stopifnot(length(eligible_users) >= 100L)
set.seed(42)
test_users <- sample(eligible_users, 100L)
heldout_games <- vapply(test_users, function(user) {
  sample(sort(unique(user_games[[user]]), method = "radix"), 1L)
}, character(1))
heldout <- data.frame(user_id = test_users, game = unname(heldout_games),
                      stringsAsFactors = FALSE)
keys <- function(x) paste(x$user_id, x$game, sep = "\r")
heldout_rows <- match(keys(heldout), keys(interactions))
stopifnot(!anyNA(heldout_rows), length(unique(heldout_rows)) == 100L)
train <- interactions[-heldout_rows, , drop = FALSE]
train$weight <- log1p(train$playtime)
train_users <- full$user_ids
train_games <- sort(unique(train$game), method = "radix")
train_matrix <- Matrix::sparseMatrix(
  i = match(train$user_id, train_users),
  j = match(train$game, train_games),
  x = train$weight,
  dims = c(length(train_users), length(train_games)),
  dimnames = list(train_users, train_games)
)
train_data <- full
train_data$interactions <- train
train_data$user_game_matrix <- train_matrix
train_data$catalog_games <- train_games
stopifnot(nrow(heldout) == 100L,
          all(!keys(heldout) %in% keys(train)),
          all(lengths(split(train$game, train$user_id))[test_users] >= 4L))

item_lists <- user_lists <- popularity_lists <- vector("list", 100L)
popularity_counts <- tabulate(match(train$game, train_games), nbins = length(train_games))
popularity_order <- order(-popularity_counts, train_games, method = "radix")
popularity_ranked <- train_games[popularity_order]
item_seeds <- character(100L)
for (i in seq_along(test_users)) {
  user <- test_users[[i]]
  retained <- train[train$user_id == user, , drop = FALSE]
  retained_games <- retained$game
  seed_order <- order(-retained$playtime, retained$game, method = "radix")
  item_seeds[[i]] <- retained$game[[seed_order[[1L]]]]
  item_answer <- recommend_similar_games(
    item_seeds[[i]], train_data, top_n = 10L, exclude_games = retained_games
  )
  user_answer <- recommend_games_for_user(user, train_data, top_n = 10L,
                                          max_neighbors = 20L)
  item_lists[[i]] <- item_answer$recommendations$game
  user_lists[[i]] <- user_answer$recommendations$game
  popularity_lists[[i]] <- head(
    popularity_ranked[!popularity_ranked %in% retained_games], 10L
  )
  stopifnot(item_seeds[[i]] %in% retained_games,
            !any(item_lists[[i]] %in% retained_games),
            !any(user_lists[[i]] %in% retained_games),
            !any(popularity_lists[[i]] %in% retained_games))
}
measure <- function(lists) {
  sizes <- lengths(lists)
  hits <- vapply(seq_along(test_users), function(i) {
    as.integer(heldout_games[[i]] %in% lists[[i]])
  }, integer(1))
  reciprocal_ranks <- vapply(seq_along(test_users), function(i) {
    rank <- match(heldout_games[[i]], lists[[i]])
    if (is.na(rank)) 0 else 1 / rank
  }, numeric(1))
  list(
    hits = hits,
    summary = c(
      hits = sum(hits), hit_rate = mean(hits), mrr = mean(reciprocal_ranks),
      short = sum(sizes > 0L & sizes < 10L), empty = sum(sizes == 0L)
    )
  )
}
item <- measure(item_lists)
user <- measure(user_lists)
popularity <- measure(popularity_lists)
unsupported <- !heldout_games %in% train_games
set.seed(42)
bootstrap_indices <- replicate(10000L, sample.int(100L, 100L, replace = TRUE))
paired_interval <- function(model_hits, baseline_hits) {
  differences <- model_hits - baseline_hits
  bootstrap <- colMeans(matrix(
    differences[as.vector(bootstrap_indices)], nrow = 100L
  ))
  c(mean(differences),
    stats::quantile(bootstrap, c(0.025, 0.975), names = FALSE))
}
item_difference <- paired_interval(item$hits, popularity$hits)
user_difference <- paired_interval(user$hits, popularity$hits)
cat("R:", R.version.string, "\n")
cat("Seed: 42; eligible users:", length(eligible_users),
    "; evaluated users:", length(test_users), "\n")
cat("Holdouts:", nrow(heldout), "; retained interactions:", nrow(train),
    "; training games:", length(train_games), "\n")
cat("Unsupported held-out user-game cases:", sum(unsupported),
    "; distinct titles:", length(unique(heldout_games[unsupported])), "\n")
report <- function(label, result) {
  x <- result$summary
  cat(sprintf(
    "%s: hits=%d/100; HitRate@10=%.4f; MRR@10=%.4f; short(1-9)=%d; empty=%d\n",
    label, as.integer(x[["hits"]]), x[["hit_rate"]], x[["mrr"]],
    as.integer(x[["short"]]), as.integer(x[["empty"]])
  ))
}
report("Item-to-item", item)
report("User-to-item", user)
report("Popularity", popularity)
cat(sprintf("Item minus popularity: %+.4f; paired bootstrap 95%% CI [%.4f, %.4f]\n",
            item_difference[[1L]], item_difference[[2L]], item_difference[[3L]]))
cat(sprintf("User minus popularity: %+.4f; paired bootstrap 95%% CI [%.4f, %.4f]\n",
            user_difference[[1L]], user_difference[[2L]], user_difference[[3L]]))
RS
```

## Measured Results

R version 4.5.3; seed 42. There were 2,436 eligible users; exactly 100 were
sampled, with one held-out game each. The rebuilt training data had 70,374
interactions and 3,597 games. One held-out user-game case (one distinct title)
had no positive-play support remaining in training. All metrics use all 100
users; empty recommendation lists count as misses. “Short” means 1–9 results;
empty lists are counted separately.

| Method | Hits | HitRate@10 | MRR@10 | Short lists | Empty lists |
|---|---:|---:|---:|---:|---:|
| Item-to-item | 25/100 | 0.2500 | 0.1238 | 1 | 0 |
| User-to-item | 22/100 | 0.2200 | 0.1124 | 18 | 5 |
| Popularity | 25/100 | 0.2500 | 0.1198 | 0 | 0 |

Paired 10,000-resample bootstrap intervals for **HitRate@10 difference from
popularity**:

| Method | Difference | 95% interval |
|---|---:|---:|
| Item-to-item | 0.0000 | [-0.0900, 0.0900] |
| User-to-item | -0.0300 | [-0.1300, 0.0700] |

## Interpretation and Limitations

The item model matched popularity on hit rate and was slightly higher on MRR
in this sample; the user model was lower on both. Both hit-rate intervals
include zero, so this experiment does not establish a hit-rate advantage over
popularity. The user model also returned fewer than ten recommendations for
23 users, including five empty lists.

The item seed was the retained game with the greatest recorded playtime;
ties were broken by game title. Each model and the popularity baseline excluded
the user's retained games. All 100 held-out pairs were removed before
rebuilding the training matrix or calculating popularity. Popularity was the
number of distinct retained training users per game, with title-based tie
breaking. The bootstrap resampled users as paired observations and used 10,000
replicates.

This is a small, single split of users with at least five played games, not a
test of low-history or cold-start performance. One random held-out event per
user is a narrow proxy for relevance; playtime units are undocumented, and
logged play does not measure satisfaction or negative preference. The item
model's one-seed protocol also uses less of each user's history than the
user-to-item model. Treat these numbers as a reproducible check, not a general
accuracy claim.
