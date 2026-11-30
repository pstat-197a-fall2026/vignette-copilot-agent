# Screenshot evidence index

Original VS Code captures of setup, each of the five workflow stages, review failures, corrections, and final results. These are milestone screenshots, not a recording of every keystroke. Full prompts, text evidence, and actual process exits are in [workflow](../workflow). No generated or recreated UI screenshots are used.

The clone itself was performed through the terminal. Later screenshots show the resulting checkout in VS Code. Restricted Mode required the user’s explicit trust approval. Codex operated VS Code and reviewed Copilot output; stage-review messages do not imply a separate human sign-off.

## 01 — Setup

VS Code initial state before opening the cloned project.

![VS Code initial state before opening the cloned project.](01-vscode-start.png)

## 02 — Setup

The terminal-cloned repository opened in VS Code; this does not depict the clone command itself.

![The terminal-cloned repository opened in VS Code; this does not depict the clone command itself.](02-clone-opened.png)

## 03 — Setup

Restricted Mode / workspace trust blocked Copilot Agent. The user later explicitly authorized trust for this clone.

![Restricted Mode / workspace trust blocked Copilot Agent. The user later explicitly authorized trust for this clone.](03-workspace-trust-blocker.png)

## 04 — Prompt 1

Planning-only prompt submitted to Copilot with repository workflow and data-inspection constraints.

![Planning-only prompt submitted to Copilot with repository workflow and data-inspection constraints.](04-copilot-planning-request.png)

## 05 — Prompt 1

Reviewing the proposed data-inspection command before execution.

![Reviewing the proposed data-inspection command before execution.](05-data-inspection-command-review.png)

## 06 — Prompt 1

Inspection command containing faulty diagnostics; full evidence is in workflow/04-inspection-observed-error.txt.

![Inspection command containing faulty diagnostics; full evidence is in workflow/04-inspection-observed-error.txt.](06-inspection-command-with-bug.png)

## 07 — Prompt 1

Copilot proposed removing low-history users/games. Review instead kept all positive pairs during preparation.

![Copilot proposed removing low-history users/games. Review instead kept all positive pairs during preparation.](07-planning-low-history-proposal.png)

## 08 — Prompt 2

Corrections and preparation-only prompt, including the corrected density and whitespace audit.

![Corrections and preparation-only prompt, including the corrected density and whitespace audit.](08-review-corrections-and-preparation-prompt.png)

## 09 — Prompt 2

Copilot generating preparation code.

![Copilot generating preparation code.](09-copilot-generating-preparation.png)

## 10 — Prompt 2

Wrong absolute output path caught before accepting the write.

![Wrong absolute output path caught before accepting the write.](10-wrong-output-path-caught.png)

## 11 — Prompt 2

Preparation completion and review checkpoint.

![Preparation completion and review checkpoint.](11-preprocessing-complete.png)

## 12 — Prompt 3

Item-model test failure and independent mathematical review.

![Item-model test failure and independent mathematical review.](12-item-test-failure-review.png)

## 13 — Prompt 3

Copilot acknowledges the incorrect expected cosine result and corrects the test.

![Copilot acknowledges the incorrect expected cosine result and corrects the test.](13-copilot-acknowledges-wrong-test.png)

## 14 — Prompt 4

Item model reviewed before starting user recommendations.

![Item model reviewed before starting user recommendations.](14-item-reviewed-user-stage-start.png)

## 15 — Prompt 4

Observed sparse-matrix API error in the user model; corrected to Matrix::colSums.

![Observed sparse-matrix API error in the user model; corrected to Matrix::colSums.](15-user-sparse-matrix-error.png)

## 16 — Prompt 5

User model reviewed and evaluation constraints submitted.

![User model reviewed and evaluation constraints submitted.](16-user-reviewed-evaluation-start.png)

## 17 — Prompt 5

Review identifies weak tests and identical bad/good demonstration code; requests executable corrections.

![Review identifies weak tests and identical bad/good demonstration code; requests executable corrections.](17-evaluation-and-demo-review.png)

## 18 — Prompt 5

Final Copilot pipeline run with corrected cold-start tests and explicit pipeline failure handling.

![Final Copilot pipeline run with corrected cold-start tests and explicit pipeline failure handling.](18-final-pipeline-run.png)

## 19 — Final verification

Copilot reports completion, successful checks, unchanged raw-data hash, and preserved teammate files. Reviewed code edits were kept.

![Copilot reports completion, successful checks, unchanged raw-data hash, and preserved teammate files. Reviewed code edits were kept.](19-copilot-completion.png)

## 20 — Final verification

Measured ranking metrics, catalog coverage, and short/empty-list rates displayed in VS Code beside the Copilot completion report.

![Measured ranking metrics, catalog coverage, and short/empty-list rates displayed in VS Code beside the Copilot completion report.](20-evaluation-chart-in-vscode.png)

## 21 — Final verification

Independent fresh-process validation log shown in VS Code: actual exits, matrix leakage audit, metric recalculation, and matching reproducibility hashes.

![Independent fresh-process validation log shown in VS Code: actual exits, matrix leakage audit, metric recalculation, and matching reproducibility hashes.](21-independent-verification-in-vscode.png)
