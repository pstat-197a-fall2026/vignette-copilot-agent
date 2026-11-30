# Codex-authored independent reviewer checks of actual saved training data.
library(Matrix)
full <- read.csv("data/processed/user_game_interactions.csv",
                 colClasses = c(user_id = "character", game_name = "character"))
held <- read.csv("outputs/tables/holdout_split_manifest.csv",
                 colClasses = "character")
key <- function(d) paste(d$user_id, d$game_name, sep = "\037")
train <- full[!key(full) %in% key(held), ]
m <- readRDS("data/processed/evaluation_train_user_game_matrix.rds")
stopifnot(inherits(m, "sparseMatrix"), Matrix::nnzero(m) == nrow(train))
indices <- cbind(match(train$user_id, rownames(m)), match(train$game_name, colnames(m)))
stopifnot(!anyNA(indices), isTRUE(all.equal(as.numeric(m[indices]), train$log1p_playtime)))
held_indices <- cbind(match(held$user_id, rownames(m)), match(held$game_name, colnames(m)))
valid <- complete.cases(held_indices)
stopifnot(all(m[held_indices[valid, , drop = FALSE]] == 0))
cat("PASS: saved sparse matrix contains exactly training pairs/values; every in-catalog holdout entry is zero.\n")

source("scripts/evaluate_recommenders.R")
source("scripts/item_item_recommender.R")
source("scripts/user_item_recommender.R")
for (u in head(sort(unique(held$user_id)), 10)) {
  seen <- train$game_name[train$user_id == u]
  history <- train[train$user_id == u, ]
  seed <- history$game_name[order(-history$log1p_playtime, history$game_name, method = "radix")][1]
  public_item <- if (sum(m[,seed] != 0) < 2) character() else suppressWarnings(recommend_similar_games(seed, exclude_games = seen, matrix_path = "data/processed/evaluation_train_user_game_matrix.rds")$recommended_game)
  public_user <- suppressWarnings(recommend_for_user(u, matrix_path = "data/processed/evaluation_train_user_game_matrix.rds")$recommended_game)
  stopifnot(identical(rank_item(m, train, u), public_item), identical(rank_user(m,u), public_user))
}
cat("PASS: evaluation and public APIs give identical rankings for ten sampled users, both models.\n")
