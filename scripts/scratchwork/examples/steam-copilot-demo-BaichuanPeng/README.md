# Steam Collaborative Filtering Demonstration

Completed with GitHub Copilot Agent in VS Code, with stage-by-stage Codex review and independent verification. Start with [usage](usage.md), [what not to do](WHAT_NOT_TO_DO.md), and the [screenshot walkthrough](screenshots/README.md).

This separate example implements preparation and collaborative filtering for
the supplied Steam interaction data. It does not modify the raw CSV or any
teammate example.

## Reproducibility

Run from this directory:

```bash
Rscript scripts/run_all.R
Rscript scripts/item_item_recommender.R --game "Dota 2" --top-n 10
Rscript scripts/user_item_recommender.R --user "62990992" --top-n 10
```

Dependencies are R plus `Matrix`. The runner prepares the data, runs the
fixture and real-data tests, creates both example CSVs, evaluates held-out
recommendations, writes static plots, and saves `sessionInfo`.

## Data and preprocessing

The source is headerless. Positive `play` rows are retained; `purchase` rows
are audited but excluded from the interaction matrix. IDs remain character
strings. Game names are trimmed. Duplicate positive play pairs use the maximum
observed value. `log1p` is applied to transformed model values. No low-history
users or games are removed during preparation.

The raw playtime unit is undocumented. It is not called hours or ratings.

## Item-to-item model

The sparse user-by-game matrix supplies game-column vectors. Cosine similarity
uses dot product divided by vector norms. Candidates require at least two
shared users. Seed and excluded games are removed before top-N ranking.

## User-to-item model

User-row cosine similarity identifies up to 20 positive-similarity neighbors.
The target user is excluded. Candidate scores are the sum of
`neighbor_similarity * neighbor_log1p_playtime`. Every target-played game is
excluded before ranking.

## Evaluation

Seed 42 randomly selects 300 eligible users with at least five unique play
games. For each user, holdout size is
`max(1, floor(0.20 * history_size))`, limited to leave at least two training
items.

Held-out rows are removed before fitting the training matrix, similarities,
support counts, and popularity. All 300 users remain in the metric denominator;
empty rankings remain failures.

Held-out games absent from the training catalog count as misses. They are not
silently removed from metric denominators.

The item baseline chooses one retained seed by highest training log1p
playtime, with game-name tie breaking. It excludes the seed and every game
played in the target user's training history before filtering and truncating
to ten.

Popularity ranks games by distinct training-user count. User-to-item retains
the top 20 positive neighbors. The three methods share the heldout split and
candidate exclusion rules.

Metrics:

- Recall@10
- Precision@10, denominator ten
- NDCG@10
- Training-catalog coverage
- Short-list rate
- Empty-list rate
- Unsupported held-out item count

No model is tuned on held-out rows.

## Candid interpretation

Numerical results are written only after executable evaluation. Metrics do not
measure semantic game quality or human preference, and a historical random
split is not a temporal simulation.

## Measured run result

The executed seed-42 split used 300 sampled users and 1,327 held-out pairs.
The training matrix contained 11,350 users and 3,570 games across 69,147
positive training pairs. There were 28 unsupported held-out pairs counted
across the 300-user cohort.

Observed held-out aggregate metrics:

| Model | Recall@10 | Precision@10 | NDCG@10 | Coverage | Short-list rate | Empty-list rate |
|---|---:|---:|---:|---:|---:|---:|
| Popularity | 0.213114247 | 0.062000000 | 0.173660911 | 0.644257703% | 0.000000 | 0.000000 |
| Item-to-item | 0.218311421 | 0.061333333 | 0.176641202 | 15.770308123% | 0.010000 | 0.003333 |
| User-to-item | 0.198488770 | 0.064666667 | 0.183327023 | 14.593837535% | 0.266667 | 0.073333 |

These are observed outputs from the repository's executable evaluation, not
claims of human preference quality. No result was used to tune model
parameters.

## Evidence and demonstrations

Observed implementation failures and independent review logs are retained under
`workflow/`. The `demonstrations/` directory contains deliberately constructed
bad examples and is explicitly separated from actual Copilot errors.

## What the results mean

Item recall exceeds popularity by only 0.00520 (about 0.52 percentage points), while its precision is slightly lower. User-based recommendations have the highest NDCG here but lower recall than popularity. The user model returns fewer than ten games for 80/300 users, including empty lists for 22/300. Item recommendations have three short lists, including one empty list. These results do not establish that either collaborative model is consistently better than popularity. No confidence intervals or repeated-split comparison were calculated.

Both collaborative methods cover more of the training catalog than popularity. Coverage measures the distinct games recommended across this cohort, not whether people liked those games. The cohort excludes users with fewer than five unique plays, so these metrics cannot describe cold-start performance for the whole dataset. Separate fixtures exercise sparse and unsupported cases. There are no timestamps, explicit ratings, or exposure logs; a random holdout cannot measure future behavior or causal effects. Playtime can reflect availability and habits, and maximum aggregation of duplicates is an explicit assumption.

![Observed held-out evaluation](outputs/figures/evaluation_metrics.png)

## Verification and provenance

The fresh-process [independent validation log](workflow/25-independent-end-to-end-validation.log) records actual exit code 0 for the full R pipeline and two reviewer audits. All 900 user/model metric rows were independently recalculated in Python. An R audit checked every saved training matrix entry and confirmed held-out entries are zero; both evaluation rankers matched their public APIs for ten sampled users. A second run reproduced the exact SHA-256 hashes of rankings, metrics, examples, split, and training matrix ([hash record](workflow/25-reproducibility-hashes.json)). Tests cover exact cosine values, invalid arguments, exclusion before truncation, sparse APIs, cold-start failures, and holdout accounting.

R 4.5.3 and Matrix 1.7.6 were used; see [sessionInfo](outputs/tables/sessionInfo.txt). The core workflow needs only R and Matrix. Optional reviewer checks use standard-library Python 3:

```bash
python3 workflow/independent_evaluation_audit.py
Rscript workflow/independent_matrix_audit.R
```

Copilot generated the R implementation and tests in the visible VS Code session (Copilot Fusion selected MAI Code 2 Flash). Codex submitted prompts, reviewed outputs, checked the math, requested fixes, authored independent audits and teaching/evidence organization, and captured screenshots. Existing teammate code was available as context and was read by Copilot. This is not a claim that all code patterns were invented from scratch. See [full provenance](workflow/21-reviewer-and-provenance.txt).

The repository was cloned through the terminal, then opened and trusted in VS Code with the user's explicit approval. The implementation and initial verification were completed locally; publication was requested afterward. The raw CSV was copied unchanged from the existing Kevin Wu example, SHA-256 `2464a568e9b6b007d13d34e2e3a6c8de00e5e7443f4913155f365aaa328c2874`. All original tracked repository files remain unchanged.

## Folder guide

- `scripts/`: preparation, both recommendation APIs/CLIs, evaluation, and one-command runner.
- `tests/`: four executable R test scripts.
- `data/`: unchanged source CSV and regenerated sparse matrices/pair table.
- `outputs/tables/`: data audits, recommendation examples, split, rankings, metrics, and R session details.
- `outputs/figures/`: data exploration and evaluation plots.
- `demonstrations/`: explicitly constructed bad-versus-correct examples, executed by the runner.
- `workflow/`: actual prompts, failures, review evidence, provenance, logs, and independent audits.
- `screenshots/`: original milestone captures and ordered captions.

Screenshots document each workflow stage and significant review checkpoints; they are not a recording of every tool call or keystroke. Historical failed logs and defective source snapshots are preserved as evidence, not as the current runnable implementation.
