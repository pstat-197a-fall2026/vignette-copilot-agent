# What not to do when building this recommender with an agent

This teaching record documents an actual VS Code / GitHub Copilot Agent session. Codex operated the UI and independently reviewed outputs. The general checklist below describes risks; the observed-error section identifies mistakes that actually occurred. Constructed demonstrations, where included, are labelled separately.

| Do not do this | What it breaks | Better prompt or check |
|---|---|---|
| Assume a root `data/` folder exists | The workflow describes a layout that this repository does not have | Inspect the file tree first; the raw CSV was found in an existing example and copied unchanged into this separate example. |
| Read the CSV with a header by default | The first observation becomes the column names | Inspect raw lines and field counts; this file has 200,000 rows and no header. |
| Ask the model to use a `rating`, `genre`, or `timestamp` column without inspecting the data | An invented schema can lead to errors or fabricated analysis | Require a schema report and explicit assertions before modeling. These fields are absent from the five-field file. |
| Treat every interaction value as playtime | 129,511 rows are purchase events, not playtime | Filter the action field before building implicit-feedback strengths. |
| Convert user IDs into numeric quantities | IDs may lose formatting and have no arithmetic meaning | Preserve them as character identifiers. |
| Trim names without checking collisions | Whitespace cleanup can merge previously distinct labels | Report raw versus trimmed labels and duplicate pairs. There are 1,221 rows with outer whitespace and 15 duplicate play pairs after trimming. |
| Sum duplicate snapshots automatically | It may count the same accumulated playtime twice | State the maximum-value aggregation assumption; timestamps are absent, so the correct interpretation cannot be proven from the CSV alone. |
| Call playtime a rating or a probability of liking a game | Engagement is not an explicit preference score | Describe it as implicit feedback and label recommendation scores correctly. Units are not documented in the CSV. |
| Densify all user similarities | Memory cost grows quadratically in the number of users | Use sparse operations and compute similarities for a target user or game. |
| Return the seed game or already-played games | The output fails the actual recommendation requirement | Remove excluded candidates before taking the top ten. |
| Always fill ten slots with zero-score or invented games | Output appears personalized without evidence | Return an honest short list or explicit cold-start result; label any popularity fallback. |
| Fit similarities before creating the holdout | Held-out information leaks into the model | Split cleaned unique pairs first and fit everything from training only. |
| Remove users for whom the model fails from the metric denominator | Reported accuracy becomes optimistically selected | Keep sampled users and count unsuccessful retrieval as zero; report failure and short-list rates. |
| Report only an attractive recommendation list | Plausible examples do not establish ranking quality | Compare to a training-only popularity baseline on the same cohort. |
| Tune repeatedly on the final test set | The test becomes training feedback | Freeze defaults first; use a separate validation split for later tuning. |
| Claim a random historical split predicts future behavior | There are no timestamps to test that claim | Report the exact split and its limits. |
| Claim “95% accurate” without a defined metric and run | This is an unsupported result, even if confidently stated | Cite the saved metric table, cohort, seed, and executable command. |
| Present a planted error as an actual Copilot hallucination | The workflow evidence becomes misleading | Keep separate labels: observed error, constructed demonstration, and general risk. |
| Pipe tests through `tee` and trust only the pipeline exit | Without `pipefail`, a failed R process can be hidden by a successful logger | Inspect logs and capture subprocess exit codes; independent validation logs record the actual R exits. |
| Treat “code generated” as “task complete” | Bugs, dependency failures, and evaluation errors remain invisible | Review each stage, run checks, save failures and fixes, then reproduce from a fresh process. |

## Observed errors in the Copilot workflow

1. **Incorrect density claim.** Copilot stated 1.7257% density. The verified calculation is `70474 / (11350 * 3598) * 100 = 0.172572623557385%`. This was a real factor-of-ten numerical error. The corrected executable preparation reports the right fraction and percentage separately. See `workflow/06-planning-response-ax.txt` and the corrected `outputs/tables/data_quality_summary.csv`.
2. **Counting whitespace after removing it.** Copilot’s inspection command applied `trimws` before checking for whitespace. The review required counting the raw input first; 1,221 rows are affected.
3. **Boolean instead of a duplicate count.** One diagnostic expression ended with `==0`, so it could not report the count requested. Final preparation now distinguishes 15 duplicate keys from 15 excess rows.
4. **Invented output path.** A proposed file write omitted a directory component and pointed outside the clone. Codex rejected that write, provided the correct repository root, and verified the implementation appeared under this example. See screenshot 10 and `workflow/08-path-correction-prompt.txt`.
5. **Unapproved filtering in the plan.** Copilot proposed dropping low-history users/games during preparation without defining a threshold. Review required keeping all positive pairs and applying support rules only during recommendation. See screenshot 07.

6. **Invented expected values in tests.** The first item test expected Alpha to outrank Beta, although manual cosine calculations give Alpha `0.5` and Beta `3/sqrt(24) ≈ 0.6123724`. A second test expected `2/3` for identical vectors, whose cosine is `1`. Both failures were preserved before correcting the assertions. See `workflow/12-item-first-failure.log`, `workflow/14-item-tie-fixture-failure.log`, and screenshots 12–13.
7. **Sparse API mismatch.** The first user-model run called base R `colSums` on a sparse Matrix object and failed with “x must be an array of at least two dimensions.” Copilot corrected it to `Matrix::colSums`; the user tests subsequently passed. See `workflow/17-user-sparse-api-failure.log` and screenshot 15.
8. **Silent CLI truncation caught in review.** The initial item CLI parsed top-N using `as.integer`, accepting fractional values by truncation. It now parses numerically and the recommender rejects non-whole inputs. Independent subprocess checks verified that `--top-n 1.5` exits with status 1. See `workflow/15-independent-item-validation.log`.

9. **A test that could pass without checking the intended behavior.** The first evaluation test used `!"G1" %in% popularity || length(popularity) <= 10`, whose second condition already held. Review required explicit candidate exclusions and exact expected output.
10. **A teaching example that demonstrated no difference.** The first constructed truncation example used the same expression for both bad and good cases. Review caught this and required executable empty-versus-CandidateB assertions. The defective source is preserved in `workflow/23-original-defective-demos.R.txt`. This defect is an observed Copilot mistake; the scenario being demonstrated remains deliberately constructed.
11. **A fixture that did not exercise its claimed edge case.** The first cohort test shared all five games across all users, so it did not demonstrate empty item recommendations. Review required user-specific games and explicit zero-result assertions.

These are observed mistakes, not proof that every AI coding session behaves this way. They illustrate why fluent output, a successful command, and a plausible plan all require review.

## Observed setup problems

1. The first clone attempt failed because the sandbox could not resolve `github.com`. An authorized network-enabled retry succeeded. This was an environment failure, not a Copilot hallucination.
2. VS Code keyboard automation did not reliably navigate the folder dialog. Accessibility-based folder selection recovered the workspace. This was a UI automation failure.
3. Copilot Agent was disabled in Restricted Mode. Automatic approval review rejected enabling workspace trust pending explicit user authorization. The user subsequently approved trusting this specific clone, and Copilot became available. This was a permission boundary, not a code failure.

## References

- [The group’s five-stage workflow](workflow/source-agentic-workflow-instructions.Rmd).
- [Sarwar et al., Item-Based Collaborative Filtering Recommendation Algorithms](https://grouplens.org/site-content/uploads/Item-Based-WWW-2001.pdf): background on collaborative filtering and item similarity.
- [R Matrix sparseMatrix documentation](https://www.stat.ethz.ch/R-manual/R-devel/library/Matrix/html/sparseMatrix.html): sparse construction, including duplicate entry behavior.

## Final check

The final code, corrected demonstrations, and all four test scripts pass through `Rscript scripts/run_all.R`. Independent matrix and metric audits also pass; see [verification](workflow/25-independent-end-to-end-validation.log). These checks establish reproducibility and the stated ranking behavior, not superior human recommendation quality.
