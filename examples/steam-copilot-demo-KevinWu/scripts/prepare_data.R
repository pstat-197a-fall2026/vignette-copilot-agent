# Prepare the Steam playtime data for collaborative filtering.
#
# Run from the project root with:
#   Rscript scripts/prepare_data.R
#
# The source file has no header. Its five fields are interpreted as user ID,
# game name, behavior, value, and an extra field. The value's unit is not
# documented in the CSV, so this script does not label it as hours.

set.seed(42)

input_path <- file.path("data", "steam-200k.csv")
processed_dir <- file.path("data", "processed")
tables_dir <- file.path("outputs", "tables")
figures_dir <- file.path("outputs", "figures")

if (!file.exists(input_path)) {
  stop(
    "Could not find ", input_path,
    ". Run this script from the project root."
  )
}
if (!requireNamespace("Matrix", quietly = TRUE)) {
  stop("The Matrix package is required. Install it before running this script.")
}

dir.create(processed_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(tables_dir, recursive = TRUE, showWarnings = FALSE)
dir.create(figures_dir, recursive = TRUE, showWarnings = FALSE)

# Keep IDs as character data so they are never treated as numeric quantities.
field_names <- c(
  "user_id",
  "game_name",
  "behavior",
  "value",
  "extra_field"
)
raw_data <- read.csv(
  input_path,
  header = FALSE,
  col.names = field_names,
  colClasses = c("character", "character", "character", "numeric", "character"),
  na.strings = c("", "NA"),
  strip.white = TRUE,
  check.names = FALSE,
  stringsAsFactors = FALSE
)

if (ncol(raw_data) != length(field_names)) {
  stop(
    "Expected ", length(field_names), " fields per row but read ",
    ncol(raw_data), ". Check the source CSV structure."
  )
}
if (nrow(raw_data) == 0L) {
  stop("The source CSV contains no data rows.")
}

# Fail explicitly on malformed required fields instead of silently dropping
# records during aggregation.
required_fields <- c("user_id", "game_name", "behavior", "value")
missing_required <- vapply(
  raw_data[required_fields],
  function(column) any(is.na(column) | trimws(as.character(column)) == ""),
  logical(1)
)
if (any(missing_required)) {
  stop(
    "Missing or blank required values in: ",
    paste(names(missing_required)[missing_required], collapse = ", ")
  )
}
if (any(!is.finite(raw_data$value))) {
  stop("The value field contains non-finite numeric values.")
}

# Normalize outer whitespace in identifiers, game names, and behavior labels.
# The original values remain available in raw_data for profiling and auditing.
if (any(trimws(raw_data$user_id) == "") ||
    any(trimws(raw_data$game_name) == "") ||
    any(trimws(raw_data$behavior) == "")) {
  stop("Blank user IDs, game names, or behavior labels remain after trimming.")
}
clean_data <- raw_data
clean_data$user_id <- trimws(clean_data$user_id)
clean_data$game_name <- trimws(clean_data$game_name)
clean_data$behavior <- trimws(clean_data$behavior)

supported_behaviors <- c("purchase", "play")
unexpected_behaviors <- setdiff(unique(clean_data$behavior), supported_behaviors)
if (length(unexpected_behaviors) > 0L) {
  stop(
    "Unsupported behavior value(s): ",
    paste(unexpected_behaviors, collapse = ", ")
  )
}

# Profile the raw fields and behaviors before filtering to play interactions.
field_roles <- c(
  user_id = "User identifier (kept as character)",
  game_name = "Game title",
  behavior = "Record type (purchase or play)",
  value = "Numeric value; playtime unit is undocumented",
  extra_field = "Unexplained extra source field"
)
column_profile <- do.call(
  rbind,
  lapply(seq_along(raw_data), function(index) {
    column <- raw_data[[index]]
    non_missing <- column[!is.na(column)]
    data.frame(
      field = names(raw_data)[index],
      inferred_role = unname(field_roles[names(raw_data)[index]]),
      storage_type = class(column)[1],
      non_missing_count = length(non_missing),
      unique_non_missing_values = length(unique(non_missing)),
      example_values = paste(head(unique(non_missing), 5L), collapse = " | "),
      stringsAsFactors = FALSE
    )
  })
)

behavior_counts <- as.data.frame(
  table(behavior = clean_data$behavior),
  stringsAsFactors = FALSE
)
names(behavior_counts)[2] <- "row_count"
behavior_counts$row_count <- as.integer(behavior_counts$row_count)

play_rows <- clean_data[clean_data$behavior == "play", , drop = FALSE]
raw_play_rows <- raw_data[raw_data$behavior == "play", , drop = FALSE]
purchase_rows <- clean_data[clean_data$behavior == "purchase", , drop = FALSE]
nonpositive_play_rows <- sum(play_rows$value <= 0)
positive_play_rows <- play_rows[play_rows$value > 0, , drop = FALSE]
raw_positive_play_rows <- raw_play_rows[
  raw_play_rows$value > 0,
  ,
  drop = FALSE
]

if (nrow(positive_play_rows) == 0L) {
  stop("No positive playtime records are available to prepare.")
}

# Aggregate repeats to one row per user-game pair using the approved maximum.
playtime_by_pair <- aggregate(
  value ~ user_id + game_name,
  data = positive_play_rows,
  FUN = max
)
names(playtime_by_pair)[names(playtime_by_pair) == "value"] <- "playtime"
playtime_by_pair <- playtime_by_pair[
  order(playtime_by_pair$user_id, playtime_by_pair$game_name),
  ,
  drop = FALSE
]
row.names(playtime_by_pair) <- NULL
playtime_by_pair$log1p_playtime <- log1p(playtime_by_pair$playtime)

if (any(!is.finite(playtime_by_pair$log1p_playtime)) ||
    any(playtime_by_pair$log1p_playtime <= 0)) {
  stop("Prepared log1p playtime values must be finite and positive.")
}

# Build a sparse matrix with users in rows and games in columns.
user_ids <- sort(unique(playtime_by_pair$user_id))
game_names <- sort(unique(playtime_by_pair$game_name))
user_index <- match(playtime_by_pair$user_id, user_ids)
game_index <- match(playtime_by_pair$game_name, game_names)
user_game_matrix <- Matrix::sparseMatrix(
  i = user_index,
  j = game_index,
  x = playtime_by_pair$log1p_playtime,
  dims = c(length(user_ids), length(game_names)),
  dimnames = list(user_ids, game_names),
  giveCsparse = TRUE
)

# Check matrix and table consistency before writing outputs.
if (nrow(playtime_by_pair) != nrow(unique(
  playtime_by_pair[c("user_id", "game_name")]
))) {
  stop("The prepared interaction table contains repeated user-game pairs.")
}
if (Matrix::nnzero(user_game_matrix) != nrow(playtime_by_pair)) {
  stop("Sparse matrix nonzero count does not match prepared interactions.")
}
matrix_values <- as.numeric(user_game_matrix[cbind(user_index, game_index)])
if (!isTRUE(all.equal(
  matrix_values,
  playtime_by_pair$log1p_playtime,
  tolerance = 0
))) {
  stop("Sparse matrix values do not match the transformed interaction table.")
}
if (nrow(user_game_matrix) != length(user_ids) ||
    ncol(user_game_matrix) != length(game_names)) {
  stop("Sparse matrix dimensions do not match its user and game indices.")
}

# Summarize activity and playtime for reproducible exploration.
user_activity <- as.data.frame(table(playtime_by_pair$user_id))
game_activity <- as.data.frame(table(playtime_by_pair$game_name))
names(user_activity) <- c("entity", "interaction_count")
names(game_activity) <- c("entity", "interaction_count")
user_activity$interaction_count <- as.integer(user_activity$interaction_count)
game_activity$interaction_count <- as.integer(game_activity$interaction_count)

activity_counts <- list(
  users = user_activity$interaction_count,
  games = game_activity$interaction_count
)
activity_summary <- do.call(
  rbind,
  lapply(names(activity_counts), function(entity_type) {
    counts <- activity_counts[[entity_type]]
    quantiles <- quantile(
      counts,
      probs = c(0, 0.25, 0.5, 0.75, 0.9, 1),
      names = FALSE
    )
    data.frame(
      entity_type = entity_type,
      entity_count = length(counts),
      minimum = quantiles[1],
      q25 = quantiles[2],
      median = quantiles[3],
      q75 = quantiles[4],
      q90 = quantiles[5],
      maximum = quantiles[6],
      stringsAsFactors = FALSE
    )
  })
)

playtime_probabilities <- c(0, 0.25, 0.5, 0.75, 0.9, 0.95, 0.99, 1)
playtime_quantiles <- data.frame(
  quantile = playtime_probabilities,
  playtime = as.numeric(
    quantile(playtime_by_pair$playtime, playtime_probabilities, names = FALSE)
  ),
  log1p_playtime = as.numeric(
    quantile(
      playtime_by_pair$log1p_playtime,
      playtime_probabilities,
      names = FALSE
    )
  )
)

matrix_cells <- as.double(nrow(user_game_matrix)) *
  as.double(ncol(user_game_matrix))
matrix_density <- Matrix::nnzero(user_game_matrix) / matrix_cells
play_pair_counts <- aggregate(
  value ~ user_id + game_name,
  data = positive_play_rows,
  FUN = length
)
repeated_play_pairs <- sum(play_pair_counts$value > 1)
repeated_play_rows <- nrow(play_rows) - nrow(play_pair_counts)
raw_play_pair_counts <- aggregate(
  value ~ user_id + game_name,
  data = raw_positive_play_rows,
  FUN = length
)
trimmed_game_name_rows <- sum(raw_data$game_name != trimws(raw_data$game_name))
trimmed_game_names_merged <- length(unique(raw_data$game_name)) -
  length(unique(trimws(raw_data$game_name)))
play_pairs_merged_by_trimming <- nrow(raw_play_pair_counts) -
  nrow(unique(data.frame(
    user_id = trimws(raw_positive_play_rows$user_id),
    game_name = trimws(raw_positive_play_rows$game_name),
    stringsAsFactors = FALSE
  )))

quality_metrics <- c(
  raw_rows = nrow(raw_data),
  raw_columns = ncol(raw_data),
  missing_cells = sum(is.na(raw_data)),
  exact_duplicate_rows = sum(duplicated(raw_data)),
  distinct_users_all_records = length(unique(raw_data$user_id)),
  distinct_users_all_records_after_trimming =
    length(unique(clean_data$user_id)),
  distinct_games_all_records_raw = length(unique(raw_data$game_name)),
  distinct_games_all_records_after_trimming =
    length(unique(clean_data$game_name)),
  game_name_rows_with_outer_whitespace = trimmed_game_name_rows,
  distinct_game_names_merged_by_trimming = trimmed_game_names_merged,
  purchase_rows = nrow(purchase_rows),
  play_rows = nrow(play_rows),
  positive_play_rows_retained = nrow(positive_play_rows),
  nonpositive_play_rows_excluded = nonpositive_play_rows,
  distinct_positive_play_pairs_before_trimming = nrow(raw_play_pair_counts),
  play_pairs_merged_by_trimming = play_pairs_merged_by_trimming,
  repeated_play_user_game_pairs = repeated_play_pairs,
  repeated_play_rows_collapsed = repeated_play_rows,
  distinct_users_in_matrix = length(user_ids),
  distinct_games_in_matrix = length(game_names),
  prepared_user_game_pairs = nrow(playtime_by_pair),
  sparse_matrix_nonzero_cells = Matrix::nnzero(user_game_matrix),
  sparse_matrix_density = matrix_density,
  extra_field_distinct_values = length(unique(raw_data$extra_field)),
  purchase_rows_with_value_not_one = sum(purchase_rows$value != 1)
)
quality_summary <- data.frame(
  metric = names(quality_metrics),
  value = vapply(unname(quality_metrics), function(value) {
    if (value == floor(value)) {
      formatC(value, format = "f", digits = 0)
    } else {
      format(value, scientific = FALSE, digits = 15, trim = TRUE)
    }
  }, character(1)),
  stringsAsFactors = FALSE
)

# Save the auditable pair-level data and sparse model-ready matrix.
write.csv(
  playtime_by_pair,
  file.path(processed_dir, "user_game_interactions.csv"),
  row.names = FALSE,
  fileEncoding = "UTF-8"
)
saveRDS(
  user_game_matrix,
  file.path(processed_dir, "user_game_log1p_matrix.rds")
)

# Save compact exploration and data-quality tables.
write.csv(
  column_profile,
  file.path(tables_dir, "column_profile.csv"),
  row.names = FALSE,
  fileEncoding = "UTF-8"
)
write.csv(
  behavior_counts,
  file.path(tables_dir, "behavior_counts.csv"),
  row.names = FALSE
)
write.csv(
  quality_summary,
  file.path(tables_dir, "data_quality_summary.csv"),
  row.names = FALSE
)
write.csv(
  activity_summary,
  file.path(tables_dir, "interaction_activity_summary.csv"),
  row.names = FALSE
)
write.csv(
  playtime_quantiles,
  file.path(tables_dir, "playtime_quantiles.csv"),
  row.names = FALSE
)

# Plot on transformed scales to make the long-tailed distributions readable.
grDevices::png(
  file.path(figures_dir, "playtime_distribution.png"),
  width = 1000,
  height = 700,
  res = 120
)
graphics::hist(
  playtime_by_pair$log1p_playtime,
  breaks = 50,
  main = "Distribution of log1p(playtime)",
  xlab = "log1p(playtime; unit not specified)",
  ylab = "User-game pairs",
  col = "steelblue",
  border = "white"
)
grDevices::dev.off()

grDevices::png(
  file.path(figures_dir, "interaction_activity.png"),
  width = 1200,
  height = 600,
  res = 120
)
graphics::par(mfrow = c(1, 2))
graphics::hist(
  log1p(user_activity$interaction_count),
  breaks = 40,
  main = "User play-history sizes",
  xlab = "log1p(number of games)",
  ylab = "Users",
  col = "darkseagreen3",
  border = "white"
)
graphics::hist(
  log1p(game_activity$interaction_count),
  breaks = 40,
  main = "Game interaction counts",
  xlab = "log1p(number of users)",
  ylab = "Games",
  col = "tan2",
  border = "white"
)
grDevices::dev.off()

cat("Data preparation completed.\n")
cat("Prepared interactions:", nrow(playtime_by_pair), "\n")
cat(
  "Sparse matrix:",
  nrow(user_game_matrix), "users x", ncol(user_game_matrix), "games;",
  "density", format(matrix_density, scientific = TRUE), "\n"
)
cat("Outputs written to data/processed/ and outputs/.\n")
