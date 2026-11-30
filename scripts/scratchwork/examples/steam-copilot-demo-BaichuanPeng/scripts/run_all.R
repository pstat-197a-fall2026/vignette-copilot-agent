run_example_command <- function(command, arguments) {
  output <- system2(
    command,
    args = arguments,
    stdout = TRUE,
    stderr = TRUE
  )
  status_value <- attr(output, "status")
  if (is.null(status_value)) {
    status_value <- 0L
  }
  log_entry <- c(
    paste("COMMAND:", paste(c(command, arguments), collapse = " ")),
    paste("EXIT:", status_value),
    output
  )
  list(status = as.integer(status_value), log = log_entry)
}

example_root <- getwd()
run_log_path <- file.path("workflow", "21-run-all.log")
dir.create("workflow", recursive = TRUE, showWarnings = FALSE)

source("scripts/prepare_data.R")
preparation <- prepare_steam_data()

source("scripts/item_item_recommender.R")
source("scripts/user_item_recommender.R")
source("scripts/evaluate_recommenders.R")

item_examples <- c(
  "Dota 2",
  "Team Fortress 2",
  "The Elder Scrolls V Skyrim"
)
item_rows <- do.call(
  rbind,
  lapply(item_examples, function(game) {
    recommend_similar_games(game, top_n = 10)
  })
)
dir.create("outputs/tables", recursive = TRUE, showWarnings = FALSE)
write.csv(
  item_rows,
  "outputs/tables/item_item_examples.csv",
  row.names = FALSE
)

user_examples <- c(
  "62990992",
  "11403772",
  "138941587",
  "47457723",
  "49893565"
)
user_rows <- do.call(
  rbind,
  lapply(user_examples, function(user_id) {
    recommend_for_user(user_id, top_n = 10)
  })
)
write.csv(
  user_rows,
  "outputs/tables/user_item_examples.csv",
  row.names = FALSE
)

test_commands <- c(
  "tests/test_prepare_data.R",
  "tests/test_item_item_recommender.R",
  "tests/test_user_item_recommender.R",
  "tests/test_evaluation.R",
  "demonstrations/constructed-failure-demos.R"
)

run_log <- character()
overall_status <- 0L
for (test_file in test_commands) {
  result <- run_example_command(
    "Rscript",
    test_file
  )
  run_log <- c(run_log, result$log, "")
  if (result$status != 0L) {
    overall_status <- result$status
  }
}

evaluation_result <- tryCatch(
  {
    run_evaluation()
    0L
  },
  error = function(condition) {
    run_log <<- c(
      run_log,
      paste("Evaluation error:", conditionMessage(condition))
    )
    1L
  }
)
if (evaluation_result != 0L) {
  overall_status <- evaluation_result
}

session_info_text <- capture.output(utils::sessionInfo())
writeLines(
  session_info_text,
  "outputs/tables/sessionInfo.txt"
)
run_log <- c(
  run_log,
  paste("WORKING DIRECTORY:", example_root),
  paste("OVERALL EXIT:", overall_status)
)
writeLines(run_log, run_log_path)

if (overall_status != 0L) {
  quit(save = "no", status = overall_status)
}

cat("End-to-end example run passed.\n")
