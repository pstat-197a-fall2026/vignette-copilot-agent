# Prepare the Steam playtime data for later collaborative filtering.
#
# Run from this example directory:
#   Rscript scripts/prepare_data.R
#
# The source has no header and the playtime unit is not specified.

prepare_steam_data <- function(
  input_path = "data/steam-200k.csv",
  processed_dir = "data/processed",
  tables_dir = "outputs/tables",
  figures_dir = "outputs/figures"
) {
  if (!requireNamespace("Matrix", quietly = TRUE)) {
    stop("The Matrix package is required.")
  }
  if (!file.exists(input_path)) {
    stop("Source CSV not found: ", input_path)
  }

  dir.create(processed_dir, recursive = TRUE, showWarnings = FALSE)
  dir.create(tables_dir, recursive = TRUE, showWarnings = FALSE)
  dir.create(figures_dir, recursive = TRUE, showWarnings = FALSE)

  raw_data <- read.csv(
    input_path,
    header = FALSE,
    col.names = c("user_id", "game_name", "behavior", "value", "extra_field"),
    colClasses = c("character", "character", "character", "numeric", "character"),
    na.strings = c("", "NA"),
    strip.white = TRUE,
    check.names = FALSE,
    stringsAsFactors = FALSE
  )

  if (ncol(raw_data) != 5L) {
    stop("Expected exactly five fields per CSV row.")
  }
  if (nrow(raw_data) == 0L) {
    stop("The source CSV contains no data rows.")
  }

  required <- c("user_id", "game_name", "behavior", "value")
  missing_required <- vapply(
    raw_data[required],
    function(x) any(is.na(x) | trimws(as.character(x)) == ""),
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

  clean_data <- raw_data
  clean_data$user_id <- trimws(clean_data$user_id)
  clean_data$game_name <- trimws(clean_data$game_name)
  clean_data$behavior <- trimws(clean_data$behavior)

  unsupported <- setdiff(unique(clean_data$behavior), c("purchase", "play"))
  if (length(unsupported) > 0L) {
    stop("Unsupported behavior value(s): ", paste(unsupported, collapse = ", "))
  }

  raw_whitespace_game_rows <- sum(
    raw_data$game_name != trimws(raw_data$game_name)
  )
  raw_whitespace_user_rows <- sum(
    raw_data$user_id != trimws(raw_data$user_id)
  )

  purchase_rows <- clean_data[clean_data$behavior == "purchase", , drop = FALSE]
  play_rows <- clean_data[clean_data$behavior == "play", , drop = FALSE]
  positive_play_rows <- play_rows[
    is.finite(play_rows$value) & play_rows$value > 0,
    ,
    drop = FALSE
  ]
  nonpositive_play_rows <- nrow(play_rows) - nrow(positive_play_rows)

  if (nrow(positive_play_rows) == 0L) {
    stop("No positive play records are available.")
  }

  key_counts_raw <- aggregate(
    value ~ user_id + game_name,
    data = positive_play_rows,
    FUN = length
  )
  duplicate_play_keys <- sum(key_counts_raw$value > 1L)
  duplicate_excess_rows <- sum(
    key_counts_raw$value[key_counts_raw$value > 1L] - 1L
  )

  interactions <- aggregate(
    value ~ user_id + game_name,
    data = positive_play_rows,
    FUN = max
  )
  names(interactions)[names(interactions) == "value"] <- "playtime"
  interactions$log1p_playtime <- log1p(interactions$playtime)
  interactions <- interactions[
    order(interactions$user_id, interactions$game_name),
    ,
    drop = FALSE
  ]
  rownames(interactions) <- NULL

  user_ids <- sort(unique(interactions$user_id))
  game_names <- sort(unique(interactions$game_name))
  user_indices <- match(interactions$user_id, user_ids)
  game_indices <- match(interactions$game_name, game_names)

  matrix <- Matrix::sparseMatrix(
    i = user_indices,
    j = game_indices,
    x = interactions$log1p_playtime,
    dims = c(length(user_ids), length(game_names)),
    dimnames = list(user_ids, game_names),
    giveCsparse = TRUE
  )

  if (Matrix::nnzero(matrix) != nrow(interactions)) {
    stop("Sparse matrix nonzero count does not match the interaction table.")
  }
  matrix_values <- as.numeric(matrix[cbind(user_indices, game_indices)])
  if (!isTRUE(all.equal(matrix_values, interactions$log1p_playtime,
                       tolerance = 1e-12))) {
    stop("Sparse matrix values do not match the interaction table.")
  }

  user_activity <- table(factor(interactions$user_id, levels = user_ids))
  game_activity <- table(factor(interactions$game_name, levels = game_names))
  matrix_density_fraction <- Matrix::nnzero(matrix) /
    (as.double(nrow(matrix)) * as.double(ncol(matrix)))

  activity_summary <- rbind(
    data.frame(
      entity_type = "user",
      entity_count = length(user_activity),
      minimum = min(user_activity),
      q25 = as.numeric(quantile(user_activity, 0.25, names = FALSE)),
      median = as.numeric(median(user_activity)),
      q75 = as.numeric(quantile(user_activity, 0.75, names = FALSE)),
      q90 = as.numeric(quantile(user_activity, 0.90, names = FALSE)),
      maximum = max(user_activity)
    ),
    data.frame(
      entity_type = "game",
      entity_count = length(game_activity),
      minimum = min(game_activity),
      q25 = as.numeric(quantile(game_activity, 0.25, names = FALSE)),
      median = as.numeric(median(game_activity)),
      q75 = as.numeric(quantile(game_activity, 0.75, names = FALSE)),
      q90 = as.numeric(quantile(game_activity, 0.90, names = FALSE)),
      maximum = max(game_activity)
    )
  )

  probabilities <- c(0, 0.25, 0.5, 0.75, 0.90, 0.95, 0.99, 1)
  playtime_quantiles <- data.frame(
    quantile = probabilities,
    playtime = as.numeric(
      quantile(interactions$playtime, probabilities, names = FALSE)
    ),
    log1p_playtime = as.numeric(
      quantile(interactions$log1p_playtime, probabilities, names = FALSE)
    )
  )

  quality_metrics <- c(
    raw_rows = nrow(raw_data),
    raw_columns = ncol(raw_data),
    missing_required_fields = sum(missing_required),
    exact_duplicate_rows = sum(duplicated(raw_data)),
    raw_user_rows_with_outer_whitespace = raw_whitespace_user_rows,
    raw_game_rows_with_outer_whitespace = raw_whitespace_game_rows,
    distinct_users_raw = length(unique(raw_data$user_id)),
    distinct_users_trimmed = length(unique(clean_data$user_id)),
    distinct_games_raw = length(unique(raw_data$game_name)),
    distinct_games_trimmed = length(unique(clean_data$game_name)),
    purchase_rows = nrow(purchase_rows),
    play_rows = nrow(play_rows),
    positive_play_rows = nrow(positive_play_rows),
    nonpositive_play_rows = nonpositive_play_rows,
    duplicate_play_keys = duplicate_play_keys,
    duplicate_excess_rows = duplicate_excess_rows,
    prepared_interactions = nrow(interactions),
    matrix_users = nrow(matrix),
    matrix_games = ncol(matrix),
    sparse_matrix_nonzero = Matrix::nnzero(matrix),
    sparse_matrix_density_fraction = matrix_density_fraction,
    sparse_matrix_density_percent = matrix_density_fraction * 100,
    extra_field_distinct_values = length(unique(raw_data$extra_field))
  )
  quality_summary <- data.frame(
    metric = names(quality_metrics),
    value = vapply(quality_metrics, function(x) {
      if (is.finite(x) && x == floor(x)) {
        formatC(x, format = "f", digits = 0)
      } else {
        format(x, scientific = FALSE, digits = 15, trim = TRUE)
      }
    }, character(1))
  )

  behavior_counts <- as.data.frame(
    table(behavior = clean_data$behavior),
    stringsAsFactors = FALSE
  )
  names(behavior_counts)[2] <- "row_count"

  column_profile <- data.frame(
    field = names(raw_data),
    inferred_role = c(
      "User identifier",
      "Game title",
      "Record action",
      "Numeric value; playtime unit unspecified",
      "Unexplained source field"
    ),
    storage_type = vapply(raw_data, function(x) class(x)[1], character(1)),
    non_missing_count = vapply(
      raw_data,
      function(x) sum(!is.na(x)),
      integer(1)
    ),
    unique_non_missing_values = vapply(
      raw_data,
      function(x) length(unique(x[!is.na(x)])),
      integer(1)
    )
  )

  write.csv(
    interactions,
    file.path(processed_dir, "user_game_interactions.csv"),
    row.names = FALSE,
    fileEncoding = "UTF-8"
  )
  saveRDS(
    matrix,
    file.path(processed_dir, "user_game_log1p_matrix.rds")
  )
  write.csv(
    quality_summary,
    file.path(tables_dir, "data_quality_summary.csv"),
    row.names = FALSE
  )
  write.csv(
    behavior_counts,
    file.path(tables_dir, "behavior_counts.csv"),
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
  write.csv(
    column_profile,
    file.path(tables_dir, "column_profile.csv"),
    row.names = FALSE
  )

  grDevices::png(
    file.path(figures_dir, "behavior_counts.png"),
    width = 900,
    height = 600,
    res = 120
  )
  graphics::barplot(
    behavior_counts$row_count,
    names.arg = behavior_counts$behavior,
    main = "Raw record counts by action",
    ylab = "Rows",
    col = c("steelblue", "darkseagreen3")
  )
  grDevices::dev.off()

  grDevices::png(
    file.path(figures_dir, "playtime_distribution.png"),
    width = 1000,
    height = 700,
    res = 120
  )
  graphics::hist(
    interactions$log1p_playtime,
    breaks = 50,
    main = "Distribution of log1p(positive playtime)",
    xlab = "log1p(playtime; unit unspecified)",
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
    log1p(as.numeric(user_activity)),
    breaks = 40,
    main = "User play-history sizes",
    xlab = "log1p(unique games)",
    ylab = "Users",
    col = "darkseagreen3",
    border = "white"
  )
  graphics::hist(
    log1p(as.numeric(game_activity)),
    breaks = 40,
    main = "Game interaction counts",
    xlab = "log1p(unique users)",
    ylab = "Games",
    col = "tan2",
    border = "white"
  )
  grDevices::dev.off()

  invisible(list(
    raw = raw_data,
    interactions = interactions,
    matrix = matrix,
    quality_summary = quality_summary,
    duplicate_play_keys = duplicate_play_keys,
    duplicate_excess_rows = duplicate_excess_rows,
    matrix_density_fraction = matrix_density_fraction
  ))
}

if (sys.nframe() == 0L) {
  result <- prepare_steam_data()
  cat("Data preparation completed.\n")
  cat("Prepared interactions:", nrow(result$interactions), "\n")
  cat(
    "Sparse matrix:", nrow(result$matrix), "users x",
    ncol(result$matrix), "games; density",
    format(result$matrix_density_fraction * 100,
           digits = 8, scientific = FALSE), "%\n"
  )
  cat("Duplicate play keys:", result$duplicate_play_keys, "\n")
  cat("Duplicate excess rows:", result$duplicate_excess_rows, "\n")
  cat("Outputs written under data/processed/ and outputs/.\n")
}
