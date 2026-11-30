# Item-to-Item Recommender Usage

Run commands from
`scripts/scratchwork/examples/steam-copilot-demo-BaichuanPeng`.

## CLI

```bash
Rscript scripts/item_item_recommender.R --game "Dota 2"
Rscript scripts/item_item_recommender.R --game "Team Fortress 2" --top-n 10
Rscript scripts/item_item_recommender.R --game "The Elder Scrolls V Skyrim" --full
Rscript scripts/item_item_recommender.R --game "Dota 2" --exclude "Counter-Strike,Team Fortress 2"
Rscript scripts/item_item_recommender.R --help
```

The default is ten recommendations. `--full` preserves the complete eligible
ranking. `--exclude` applies exclusions before ranking is truncated.
The `--top-n` and `--top_n` CLI forms accept only numeric positive whole
numbers. A fractional value such as `1.5` is rejected instead of truncated.

## R function

```r
source("scripts/item_item_recommender.R")
recommend_similar_games("Dota 2")
recommend_similar_games("Dota 2", top_n = NULL)
recommend_similar_games(
  "Dota 2",
  top_n = 10,
  exclude_games = c("Team Fortress 2")
)
```

## Method

Games are columns in the prepared sparse `Matrix`. Values are `log1p` positive
playtime. Cosine similarity is computed as:

`dot(game_a, game_b) / (norm(game_a) * norm(game_b))`

Only candidates with at least two shared users are eligible. The seed game and
any requested excluded games are removed before top-N selection. Ranking is
deterministic: cosine similarity descending, then game name ascending.

The output contains:

- `rank`
- `recommended_game`
- `cosine_similarity`
- `shared_users`
- `seed_game`

An unknown game causes an explicit error. A known game with fewer than two
players causes an explicit insufficient-history error. A game with enough
players but no qualifying candidate returns zero rows with a warning.

# User-to-Item Recommender Usage

Run these commands from
`scripts/scratchwork/examples/steam-copilot-demo-BaichuanPeng`.

```bash
Rscript scripts/user_item_recommender.R --user "62990992"
Rscript scripts/user_item_recommender.R --user "11403772" --top-n 10
Rscript scripts/user_item_recommender.R --help
```

The target user must have at least two positive play interactions. The model
uses row cosine similarity to select up to 20 positive-similarity neighbors,
excluding the target itself. Each candidate receives the sum of
`neighbor_similarity * neighbor_log1p_playtime`.

Games played by the target are removed before top-N ranking. The output
includes the weighted score, candidate neighbor support, target history count,
and positive-neighbor count. Unknown users and insufficient-history users
produce explicit errors. Users with no positive-similarity neighbor produce an
explicit zero-recommendation warning.
