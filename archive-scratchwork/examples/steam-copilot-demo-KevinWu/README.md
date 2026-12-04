# NOTE
This README is an archived copy and the maintained project and run instructions are at the repository root.

# Steam Game Recommendation Case

This R case prepares Steam playtime data, implements item-to-item and user-to-item
collaborative filtering, and evaluates both against a training-only popularity
baseline. It was developed through the group's five-stage GitHub Copilot Agent
workflow. The source CSV is preserved; the only package dependency is `Matrix`.

The included `data/steam-200k.csv` is the unchanged CSV from the
[earlier Steam recommendation project](https://github.com/realwutest/steam-game-recommender/blob/main/steam-200k.csv).
That project's README identifies the source as the public Steam Video Games
dataset on Kaggle. The demo uses a historical snapshot, without API access.

## Run

From the project root:

```sh
Rscript scripts/run_all.R
```

R and `Matrix` must be installed. All paths are relative to the project root.
Evaluation uses a fixed random seed of 42. To run only data preparation, use
`Rscript scripts/prepare_data.R`.

## Preparation decisions

- The input CSV has no header. The script assigns inferred names to its five
  fields: `user_id`, `game_name`, `behavior`, `value`, and `extra_field`.
- User IDs are read and retained as character identifiers.
- Outer whitespace is trimmed from user IDs, game names, and behavior labels.
  The source values are profiled before trimming; trimming game-name whitespace
  can merge labels or user-game pairs that differ only by outer whitespace.
- Only `play` records with positive values are included in the prepared
  interactions. `purchase` records are counted and profiled but are not used as
  playtime feedback.
- Repeated positive play records for the same user-game pair are combined using
  the maximum value. This follows the approved decision and avoids summing
  repeated snapshots.
- The stored interaction table includes the aggregated value and its
  `log1p`-transformed value. The sparse matrix stores `log1p` values, with users
  as rows and games as columns.
- The CSV does not document the unit of `value`; outputs therefore call it
  playtime without labeling it as hours.
- The extra field is profiled but not used in the model-ready matrix.
- Missing required values, non-finite values, and unexpected behavior labels
  cause the script to stop with an error. Nonpositive play values are counted
  and excluded.

## Outputs

- `data/processed/user_game_interactions.csv`: one row per user-game pair, with
  maximum positive playtime and `log1p_playtime`.
- `data/processed/user_game_log1p_matrix.rds`: a sparse `Matrix` object with
  users as rows, games as columns, and `log1p_playtime` as nonzero values.
- `outputs/tables/`: raw column profile, behavior counts, data-quality summary,
  interaction activity summary, and playtime quantiles.
- `outputs/figures/`: transformed playtime distribution and user/game activity
  histograms.

The script checks that the prepared pair table has no repeated user-game keys,
all transformed values are finite and positive, and the sparse matrix's
nonzero count matches the prepared interactions.

## Item-to-item recommendations

The item-to-item recommender uses cosine similarity between game columns in
`user_game_log1p_matrix.rds`. Similarity therefore reflects overlap in users
and their transformed playtime patterns, not game metadata.

From the project root, run:

```sh
Rscript scripts/item_item_recommender.R "The Elder Scrolls V Skyrim"
```

In an R session, source `scripts/item_item_recommender.R` and call
`recommend_similar_games("The Elder Scrolls V Skyrim")`. The function returns
up to 10 ranked games with cosine similarity, the number of users who played
both games, and each game's distinct-player count. The input game is excluded.
Passing `top_n = NULL` returns the full supported ranking for downstream
candidate filtering.

To avoid recommendations based on a single shared player, an input game must
have at least two distinct players, and each recommendation must share at least
two players with the input. If fewer than 10 games meet this support threshold,
the function warns and returns the available results. Unknown games and inputs
with too little history produce explicit errors. Ties are resolved by shared
player count and then game title for deterministic rankings.

Run the item-to-item checks from the project root with:

```sh
Rscript tests/test_item_item_recommender.R
```

## User-to-item recommendations

The user-to-item recommender compares user rows in the same sparse matrix
using cosine similarity. It excludes the target user and selects up to
**K = 20** other users with positive similarity. For an unseen game `g`, the
score is:

```text
score(user, g) = sum over selected neighbors v who played g:
                 cosine(user, v) * log1p(playtime(v, g))
```

Games the target user has played are excluded before ranking. Results include
the weighted score, how many selected neighbors played each game, the number
of neighbors used, and the target user's history size. User IDs must be passed
as character strings, for example `recommend_games_for_user("62990992")`.
Users with fewer than two played games or no positively similar users receive
an explicit error. If fewer than 20 neighbors or 10 recommendations are
available, the function warns and uses the available data. Ties are resolved
deterministically.

Run the user-to-item checks from the project root with:

```sh
Rscript tests/test_user_item_recommender.R
```

## Example recommendation tables

Regenerate both fixed example tables from the prepared matrix with:

```sh
Rscript scripts/generate_example_recommendations.R
```

The script writes
`outputs/tables/item_item_recommendation_examples.csv` and
`outputs/tables/user_item_recommendation_examples.csv`. The example inputs are
fixed in the script, and both recommenders use deterministic tie-breaking, so
the tables can be recreated for teaching materials.

## Evaluation

Run the evaluation from the project root with:

```sh
Rscript scripts/evaluate_recommenders.R
```

It uses seed 42 to sample up to 300 users with at least five observed games,
then holds out approximately 20% of each sampled user's games while retaining
at least two for training. Other users remain fully in training. The item-item
evaluation is a **single-seed retrieval task**: one seed is selected from
retained history using training-only item support, the full supported cosine
ranking is retrieved, retained games are removed, and the first 10 remaining
games are evaluated. This evaluation-only retrieval step preserves the
recommender's public `top_n = 10` default and does not change its
similarity/support method. Original pre-filter ranks are preserved in the
saved list.
The user-item model uses the fixed K = 20 default. A popularity baseline ranks games by distinct
training-user counts. The same eligible users and retained-history exclusions
are used for all methods.

Recall@10 and NDCG@10 use every held-out game in the denominator, including
games absent from the training catalog; such games cannot be recommended and
are counted explicitly. Coverage is the share of the training catalog
recommended at least once. This random historical holdout is not a temporal
split and should not be interpreted as future-prediction performance. Model
defaults are not tuned on held-out outcomes.

Evaluation outputs include split assignments, user eligibility, per-user
metrics, recommendation lists, aggregate metrics, a cohort/short-list summary,
methodology notes, and a figure under `outputs/tables/` and
`outputs/figures/`.

To regenerate preparation, both example tables, and evaluation in a fresh R
process, run from the project root:

```sh
Rscript scripts/run_all.R
```

## Workflow record and teaching screenshots

This is Kevin Wu's worked example for Group 7. The R code was generated and
revised with GitHub Copilot Agent, with AI-assisted operation, review, and
independent validation.

The case follows the group's [five preset prompts](../../../agentic-workflow-instructions.Rmd).
The [actual prompts used](workflow/actual-prompts.txt) preserve the additional
implementation decisions and the two follow-up messages.

The [15 annotated screenshots](../../img/kevin-wu/README.md) document planning,
command approval, debugging, recommendation outputs, the evaluation correction,
and the final results. They are available as original PNG files for the
teaching document and presentation.

The reported evaluation is one fixed historical-interaction holdout. Popularity
had the highest Recall@10 and NDCG@10 on this split; the collaborative methods
covered a broader set of games. Item-to-item results use a single seed game,
while user-to-item results use retained user history.
