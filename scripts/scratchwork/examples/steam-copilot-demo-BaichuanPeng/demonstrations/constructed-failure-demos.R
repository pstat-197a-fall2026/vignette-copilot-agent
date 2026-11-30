# Constructed demonstrations only.
# These are intentionally bad examples for teaching, not observed Copilot
# failures or evidence of spontaneous hallucination.

cat("CONSTRUCTED DEMONSTRATION 1: invented rating column\n")
constructed_schema <- data.frame(
  user_id = "u1",
  game_name = "A",
  behavior = "play",
  value = 1,
  stringsAsFactors = FALSE
)
invented_rating_error <- tryCatch(
  {
    stopifnot("rating" %in% names(constructed_schema))
  },
  error = function(condition) condition
)
stopifnot(inherits(invented_rating_error, "error"))
cat("A nonexistent rating column was not invented or silently substituted.\n")

cat("\nCONSTRUCTED DEMONSTRATION 2: holdout leakage\n")
leaked_train <- c("A", "B", "C")
heldout <- c("C")
stopifnot("C" %in% leaked_train)
cat(
  "Leaked ranking catalog:",
  paste(leaked_train, collapse = ", "),
  "\n"
)
cat("Bad overlap:", paste(intersect(leaked_train, heldout), collapse = ", "), "\n")

corrected_train <- setdiff(leaked_train, heldout)
stopifnot(length(intersect(corrected_train, heldout)) == 0L)
cat("Corrected disjoint training catalog:", paste(corrected_train, collapse = ", "), "\n")

cat("\nCONSTRUCTED DEMONSTRATION 3: truncation-before-exclusion\n")
raw_top <- c("PlayedA", "CandidateB", "CandidateC")
excluded <- c("PlayedA")
bad_rank_then_exclude <- setdiff(head(raw_top, 1), excluded)
good_exclude_then_rank <- head(setdiff(raw_top, excluded), 1)
cat(
  "Incorrect truncation-before-exclusion may return fewer candidates:",
  paste(bad_rank_then_exclude, collapse = ", "),
  "\n"
)
cat(
  "Exclusion must occur before top-N:",
  paste(good_exclude_then_rank, collapse = ", "),
  "\n"
)
stopifnot(
  length(bad_rank_then_exclude) == 0L,
  identical(good_exclude_then_rank, "CandidateB")
)
