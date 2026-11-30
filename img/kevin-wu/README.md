# Kevin Wu's Copilot case screenshots

These 15 original VS Code screenshots accompany the [Steam recommendation case](../../examples/steam-copilot-demo-KevinWu/README.md). Click a preview to open the full-resolution PNG.

Suggested presentation selections: 03 (planning), 04 or 08 (debugging), 09–10 (recommendation examples), 11 and 15 (evaluation correction), and 14 (results). The case used the preset prompts plus the [recorded supplementary messages](../../examples/steam-copilot-demo-KevinWu/workflow/actual-prompts.txt).

## 01 Initial workspace

Starting with the original CSV in a separate case folder.

[![Initial workspace](01-initial-workspace.png)](01-initial-workspace.png)

## 02 Reviewing the inspection command

Copilot requests permission to inspect the CSV before implementation.

[![Reviewing the inspection command](02-planning-command-review.png)](02-planning-command-review.png)

## 03 Data findings and plan

Headerless data, sparse interactions, duplicate records, and modeling assumptions.

[![Data findings and plan](03-data-findings-and-plan.png)](03-data-findings-and-plan.png)

## 04 First-run validation failure

The duplicate-pair check counted columns instead of rows; Copilot explains its correction.

[![First-run validation failure](04-first-run-validation-error.png)](04-first-run-validation-error.png)

## 05 Numeric tolerance check

CSV and RDS transformed values require an appropriate floating-point comparison tolerance.

[![Numeric tolerance check](05-numeric-tolerance-and-validation.png)](05-numeric-tolerance-and-validation.png)

## 06 Data preparation complete

70,474 interactions; 11,350 users; 3,598 games; documented whitespace normalization.

[![Data preparation complete](06-data-preparation-complete.png)](06-data-preparation-complete.png)

## 07 Item recommendation checks

Reviewing execution of the item recommender and multiple game examples.

[![Item recommendation checks](07-item-code-and-test-review.png)](07-item-code-and-test-review.png)

## 08 Empty-result correction

A zero-row result exposed a scalar metadata-column mismatch.

[![Empty-result correction](08-item-empty-result-debugging.png)](08-item-empty-result-debugging.png)

## 09 Item recommendation complete

Cosine recommendations, the shared-player support rule, and example inputs.

[![Item recommendation complete](09-item-recommendation-complete.png)](09-item-recommendation-complete.png)

## 10 User recommendation complete

K=20 neighbors, weighted scores, played-game exclusion, and saved example tables.

[![User recommendation complete](10-user-recommendation-complete.png)](10-user-recommendation-complete.png)

## 11 Evaluation filtering correction

Feedback requests consistent candidate exclusions before the top-ten cutoff.

[![Evaluation filtering correction](11-evaluation-review-and-correction.png)](11-evaluation-review-and-correction.png)

## 12 Evaluation and reproduction

The 300-user evaluation is followed by a fresh-process run_all.R check.

[![Evaluation and reproduction](12-evaluation-results-and-reproduction.png)](12-evaluation-results-and-reproduction.png)

## 13 Verified metrics

Final metrics and limitations, including the popularity baseline and short recommendation lists.

[![Verified metrics](13-final-verified-metrics.png)](13-final-verified-metrics.png)

## 14 Evaluation figure in VS Code

The generated ranking-quality and catalog-coverage plot in the actual workspace.

[![Evaluation figure in VS Code](14-evaluation-figure-in-vscode.png)](14-evaluation-figure-in-vscode.png)

## 15 Corrected filtering code

Full supported ranking, retained-game exclusion, and then the top-ten cutoff.

[![Corrected filtering code](15-corrected-filter-before-top10-code.png)](15-corrected-filter-before-top10-code.png)
