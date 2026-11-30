# Rebuild project artifacts from the project root:
#   Rscript scripts/run_all.R

if (!file.exists(file.path("data", "steam-200k.csv"))) {
  stop("Run this script from the project root.", call. = FALSE)
}

source(file.path("scripts", "prepare_data.R"))
source(file.path("scripts", "generate_example_recommendations.R"))
source(file.path("scripts", "evaluate_recommenders.R"))
run_recommender_evaluation()
