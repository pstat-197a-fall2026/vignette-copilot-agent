# Approved Plan - Steam Collaborative Filtering Demonstration

## Stage

Historical checkpoint: this plan initially authorized Prompt 2 only. Codex subsequently reviewed preparation, item recommendations, and user recommendations before submitting the next stage. See prompts 09, 16, and 20 in this folder. The user delegated completion; these are Codex review decisions, not separate human approvals.

## Corrected observed data findings

The raw file is headerless and has five fields. Direct inspection found:

- 200,000 raw rows.
- 129,511 purchase rows and 70,489 play rows.
- 12,393 distinct user IDs across the raw file.
- 5,155 distinct raw game labels and 5,153 after trimming whitespace.
- 11,350 users and 3,598 games in positive play rows.
- 70,474 unique positive `(user_id, game_name)` pairs.
- 15 duplicate play keys, with 15 excess rows to be collapsed.
- 1,221 raw rows have game-name outer whitespace.
- No positive play value is missing or nonfinite.
- The sparse play matrix has 11,350 rows and 3,598 columns.

Codex independent review identified two errors in the earlier planning:

- Density was written as 1.7257% instead of
  `70474 / (11350 * 3598) * 100 = 0.1725726%`.
- Counting whitespace after trimming incorrectly forced the affected-row count
  to zero. The raw count is 1,221 rows.

These are observed mistakes in the actual Copilot session, not deliberately planted demonstrations.

## Observed path-generation error

During implementation, a preparation patch used an incorrect absolute-path
prefix omitting `https-github-com-pstat-197a-fall2026`. The attempted path was
outside the repository example. It was rejected and no files were created at
that wrong location. This remains an observed tooling/editing error and is
not represented as a hallucination.

## Approved preprocessing

1. Read all CSV records with `header = FALSE` and assign field names locally.
2. Keep user IDs as character values.
3. Trim outer whitespace from user IDs, game names, and behavior labels.
4. Validate exactly five fields, blank required fields, numeric finiteness,
   and the allowed actions `purchase` and `play`.
5. Separate purchase and play records. Purchase rows are retained for audit
   only and do not enter the interaction matrix.
6. Retain positive play records. The numeric unit is unspecified and is not
   described as hours or ratings.
7. Aggregate duplicate positive `(user_id, game_name)` pairs using `max`, as
   approved. The source has no timestamps.
8. Compute `log1p(playtime)` for model-ready values.
9. Build a sparse user-by-game `Matrix` containing every retained positive
   pair. No low-history users or games are dropped during preparation.
10. Save an auditable pair table and sparse RDS, quality tables, and plots.

## Holdout plan for a later stage

The seed will be 42. Evaluation will select 300 eligible users with at least
five history games. Each eligible user will receive
`floor(20% of unique history)` held-out items, at least one and limited so that
at least two items remain in training. Every held-out item remains in the
metric denominator even if it is absent from the later training catalog. A
single item seed is chosen only from retained training history.

## Stage review record

Prompt 2 stopped after preparation. Codex reviewed each stage before continuing: preparation evidence is in `10-independent-preparation-review.txt`, item evidence in `15-independent-item-validation.log`, and user evidence in `19-independent-user-validation.log`. Evaluation review is recorded in `22-evaluation-review-correction.txt` and the final independent audit. No methodology was tuned against the held-out results.
