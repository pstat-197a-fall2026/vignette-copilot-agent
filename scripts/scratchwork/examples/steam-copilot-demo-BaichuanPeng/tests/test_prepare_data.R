source("scripts/prepare_data.R")

expect_error <- function(expression, pattern) {
  error <- tryCatch(
    {
      force(expression)
      NULL
    },
    error = function(condition) condition
  )
  stopifnot(
    inherits(error, "error"),
    grepl(pattern, conditionMessage(error), fixed = TRUE)
  )
}

local({
  fixture_dir <- tempfile("steam-prep-fixture")
  dir.create(fixture_dir)
  on.exit(unlink(fixture_dir, recursive = TRUE), add = TRUE)

  fixture_file <- file.path(fixture_dir, "fixture.csv")
  writeLines(
    c(
      'u1,"  Alpha  ",purchase,1,0',
      'u1,"  Alpha  ",play,2.5,0',
      'u1,"  Alpha  ",play,4.0,0',
      'u1,Beta,play,1.0,0',
      'u2,Alpha,play,3.0,0',
      'u2,Gamma,play,0.0,0',
      'u3,Beta,purchase,1,0'
    ),
    fixture_file
  )

  result <- prepare_steam_data(
    input_path = fixture_file,
    processed_dir = file.path(fixture_dir, "processed"),
    tables_dir = file.path(fixture_dir, "tables"),
    figures_dir = file.path(fixture_dir, "figures")
  )

  stopifnot(
    nrow(result$interactions) == 3L,
    result$duplicate_play_keys == 1L,
    result$duplicate_excess_rows == 1L,
    result$interactions$playtime[
      result$interactions$user_id == "u1" &
        result$interactions$game_name == "Alpha"
    ] == 4,
    identical(dim(result$matrix), c(2L, 2L)),
    Matrix::nnzero(result$matrix) == 3L,
    "u1" %in% rownames(result$matrix),
    "u2" %in% rownames(result$matrix),
    "Alpha" %in% colnames(result$matrix),
    "Beta" %in% colnames(result$matrix)
  )

  stopifnot(
    file.exists(file.path(
      fixture_dir, "processed", "user_game_log1p_matrix.rds"
    )),
    file.exists(file.path(
      fixture_dir, "processed", "user_game_interactions.csv"
    )),
    file.exists(file.path(
      fixture_dir, "figures", "interaction_activity.png"
    ))
  )

  bad_file <- file.path(fixture_dir, "bad.csv")
  writeLines(c('u1,Alpha,rating,1,0'), bad_file)
  expect_error(
    prepare_steam_data(
      bad_file,
      file.path(fixture_dir, "bad-processed"),
      file.path(fixture_dir, "bad-tables"),
      file.path(fixture_dir, "bad-figures")
    ),
    "Unsupported behavior"
  )

  blank_file <- file.path(fixture_dir, "blank.csv")
  writeLines(c('u1,,play,1,0'), blank_file)
  expect_error(
    prepare_steam_data(
      blank_file,
      file.path(fixture_dir, "blank-processed"),
      file.path(fixture_dir, "blank-tables"),
      file.path(fixture_dir, "blank-figures")
    ),
    "Missing or blank required values"
  )

  finite_file <- file.path(fixture_dir, "finite.csv")
  writeLines(c('u1,Alpha,play,Inf,0'), finite_file)
  expect_error(
    prepare_steam_data(
      finite_file,
      file.path(fixture_dir, "finite-processed"),
      file.path(fixture_dir, "finite-tables"),
      file.path(fixture_dir, "finite-figures")
    ),
    "non-finite"
  )
})

interaction_matrix <- readRDS("data/processed/user_game_log1p_matrix.rds")
interactions <- read.csv(
  "data/processed/user_game_interactions.csv",
  stringsAsFactors = FALSE
)

stopifnot(
  inherits(interaction_matrix, "sparseMatrix"),
  nrow(interaction_matrix) == 11350L,
  ncol(interaction_matrix) == 3598L,
  Matrix::nnzero(interaction_matrix) == 70474L,
  nrow(interactions) == 70474L,
  all(interactions$playtime > 0),
  all(is.finite(interactions$log1p_playtime)),
  nrow(unique(interactions[c("user_id", "game_name")])) == 70474L
)

cat("Steam data preparation tests passed.\n")
