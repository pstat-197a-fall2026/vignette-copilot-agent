# Steam recommendation system: five conversations with Copilot Agent

This is a deliberately small rebuild: two R source files, with the conversation and screenshots kept separately. The checkout is `/Users/baichuan/Documents/Projects/vignette-copilot-agent`.

The session took place in VS Code's **Agents** window. Prompts 1, 2, and 5 use **Interactive** mode for discussion. Prompts 3 and 4 use **Autopilot** mode for implementation and execution, with manual command permissions retained. Copilot Fusion selected GPT-6 Luna in this session.

The first-person prompts below were submitted on the project owner's behalf through assistant-operated VS Code. Copilot wrote the implementation; outputs were reviewed and independently checked. Screenshots are actual UI captures, not reconstructed conversations.

The process materials now live in `scripts/scratchwork/img/baichuan_process/`. Paths inside quoted prompts record what was sent during the session.

## Scope

- `item_to_item.R`: shared data preparation plus item-to-item cosine recommendations.
- `user_to_item.R`: user-to-item recommendations, reusing the preparation from the first file.
- No copied CSV, generated matrices, separate runner, or standalone test/evaluation source files.
- The earlier large example was removed from the working tree; it remains recoverable in Git history. Teammate work was preserved, including the updated workflow instructions under `workflow/`.

## 1. Discuss the project and inspect the data

**Prompt sent:**

> I’m working on our Steam game recommendation project. Please read scripts/agentic-workflow-instructions.Rmd and help me with Prompt 1 first. I want to keep this version simple: just two R files in scripts/scratchwork/examples/steam-agent-BaichuanPeng, one for item-to-item recommendations and one for user-to-item recommendations. Prompts 1, 2, and 5 should mostly be conversations where we inspect, decide, and interpret; please don’t create extra code files for those stages. First find the actual dataset and inspect it without copying an existing recommender. What does the data contain, what could go wrong, and what simple approach would you suggest? Don’t write code files yet. You can run read-only checks. Please explain the assumptions and suggest a short next prompt I could use. Keep other people’s work unchanged.

Copilot found two identical CSV copies rather than assuming the root `data/` folder existed. It inspected the actual headerless five-field data: 200,000 rows, 129,511 purchase events, and 70,489 play events. It proposed sparse cosine collaborative filtering and suggested a follow-up prompt about repeated play rows and purchase-only exclusions.

One assumption needed attention: the answer called the values “apparently hours,” while explicitly acknowledging that the interpretation was unconfirmed. The next prompt challenged that wording; this is an observed unsupported unit inference, not a fabricated schema or a confirmed false result.

![Agent mode menu](screenshots/01-agent-mode.png)
![Planning response and suggested follow-up](screenshots/03-prompt-1-plan.png)

## 2. Discuss preparation choices

**Prompt sent:**

> That sounds reasonable. For Prompt 2, let’s settle the cleaning choices before coding. I don’t see a source for the units, so please call the values playtime rather than hours. Could you check whitespace in game names before and after trimming, and tell me how that changes duplicate play pairs? I’d keep user IDs as text, use positive play rows only, take the maximum for repeated user-game rows, then apply log1p. I know maximum is an assumption since we don’t have timestamps. Let’s exclude games already played, but keep purchased-and-unplayed games eligible. Please keep low-history users in the data and explain how each model will handle insufficient evidence. Can the first R file hold the shared preparation function and the second reuse it, so we still have only two code files? Please inspect and discuss this in chat, without creating files yet. Also, the team’s latest update moved the workflow instructions to workflow/agentic-workflow-instructions.Rmd.

The conversation settled on positive play rows, character user IDs, trimmed titles, maximum playtime per user-game pair, then `log1p`. Maximum aggregation is an assumption because the file has no timestamps. Purchase events supply neither playtime weights nor an exclusion rule for purchased-but-unplayed games.

Copilot checked 1,221 title rows with trailing whitespace (359 among play rows). Trimming increases repeated play-pair keys from 12 to 15, leaving 70,474 distinct play pairs across 11,350 users and 3,598 games. Users are not removed for sparse history. The 1,043 purchase-only users have no positive-play evidence and need an explicit no-recommendation response.

No implementation files were created in stages 1 or 2. This intentionally follows the requested discussion-based adaptation of the group's workflow.

![Preparation discussion](screenshots/04-prompt-2-discussion.png)
![Cleaning agreement](screenshots/05-cleaning-agreement.png)

## 3. Build the item recommender in Autopilot

**Prompt sent:**

> I agree with those cleaning choices. I’ve switched to Autopilot for Prompt 3. Please implement just item_to_item.R in scripts/scratchwork/examples/steam-agent-BaichuanPeng. Include the shared preparation function and a simple item-to-item cosine recommender using R and Matrix. Read the existing raw CSV without copying or changing it. I want to give it a game name and get up to 10 ranked similar games, with the seed excluded and an explanation if the data is too sparse. Please require at least two shared players so one accidental overlap doesn’t look convincing. Keep the code readable and short; no extra source files, test files, saved matrices, or output folders. Functions should be safe to source, and please show the usage in comments. Run a few example games and small in-memory checks for the cosine calculation, ties, exclusions, and invalid input. If anything fails, show the failure and fix it. Stop after this item model and explain what you checked; don’t build the user model yet.

![Autopilot item implementation request](screenshots/06-autopilot-item-prompt.png)

The item function was implemented and exercised on Dota 2, Team Fortress 2, and The Elder Scrolls V Skyrim. An independent three-user fixture checked cosine 1 for identical vectors and sqrt(2/3) for partial overlap. Checks also covered the two-player support rule, seed exclusion, descending scores, and rejection of fractional top-N. The model passed these checks; no test failure was invented for the demonstration.

![Item completion](screenshots/08-item-model-complete.png)

## 4. Build the user recommender in Autopilot

**Prompt sent:**

> The item results look sensible, and the small cosine check passed. Let’s do Prompt 4 now in Autopilot: add user_to_item.R beside the first file and reuse its preparation code. Given a user ID, use up to 20 positively similar users and similarity-weighted playtime to recommend up to 10 games they haven’t played. Please return a useful explanation for an unknown user, no play history, or no supported candidates, and flag very limited evidence. Keep it simple and make sourcing safe. Please also add an optional exclude_games argument to the item function so we can remove a user’s retained games BEFORE selecting ten during evaluation; its normal behavior should stay the same. Run several real users and a small hand-checkable example, checking that known games never appear. Keep any tests in the terminal, not extra files. Stop after both models work and show me how to use them.

![Autopilot user implementation request](screenshots/09-autopilot-user-prompt.png)

The user model uses up to 20 positive-cosine neighbors, excludes the target user, scores games with the sum of neighbor similarity times log-transformed playtime, and removes already-played games before ranking. Ties are deterministic. The item function also gained optional exclusions for a fair user-level evaluation.

### A real failure and the follow-up

**Prompt sent after an independent check failed:**

> I tried the functions too. The cosine values, weighted scores, and exclusions passed, but I found a source-loading problem. This fails even though I am using source(): local({ p <- normalizePath("scripts/scratchwork/examples/steam-agent-BaichuanPeng/user_to_item.R"); old <- getwd(); on.exit(setwd(old)); setwd(tempdir()); env <- new.env(); source(p, local = env) }). The error is: "Source this file with source() so its sibling item_to_item.R can be found." It looks like sys.frame(1)$ofile assumes the caller is always the top-level source call. Can you reproduce and fix that without adding another file, then rerun this case? Please mention the actual cause in your reply so I can document the failure honestly.

The first implementation used `sys.frame(1)$ofile` to find the sibling file. That assumption fails when `source()` runs inside `local()` or another wrapper. The independent process exited with status 1 after all preceding model checks had passed. Copilot reproduced the error and changed the lookup to search the active call frames from the innermost outward. The same independent check then exited with status 0, including loading into a separate environment from another working directory.

```text
Error: Source this file with source() so its sibling item_to_item.R can be found.
Execution halted
```

This was an actual implementation bug, not a deliberately planted failure. A model can produce correct recommendation math and still mishandle how its code is loaded.

![Source-loading bug reported in chat](screenshots/10-real-source-loading-bug.png)
![Agent reproducing and repairing the bug](screenshots/11-agent-fixes-source-loading.png)

## 5. Discuss and run a small holdout evaluation

**Discussion prompt:**

> That fix passes my check now. For Prompt 5, I want to talk through evaluation before we run anything. How can we tell whether these models do better than simply recommending popular games? Please suggest a small, fair holdout experiment we can run in the terminal using our two files, without creating an evaluation script or changing the models. I’m thinking of 100 users with at least five played games, seed 42, and one held-out game per user. Explain exactly how we avoid leaking those games into similarities or popularity, how the item model gets a seed game from retained history, and how we count users who get no recommendations. Also help me explain what not to do in the vignette: unverified units, assuming generated code has no bugs, and making accuracy claims from a nice-looking list. Please separate problems we actually observed from hypothetical risks.

Copilot proposed a shared user-level holdout, with all held-out pairs removed before creating the training matrix and popularity counts. It explained that one held-out game per user makes HitRate@10 equal Recall@10, and that empty lists must remain misses. It distinguished the observed unit inference and sourcing bug from hypothetical leakage and overclaiming risks.

![Evaluation discussion](screenshots/13-prompt-5-discussion.png)
![Evaluation plan and cautions](screenshots/14-evaluation-plan-and-cautions.png)

**Follow-up decision before seeing results:**

> Yes, let’s run that small experiment. Use the most-played retained game as the item seed, with a title tie-break, so that rule is easy to explain. Keep seed 42, exactly 100 eligible users, one held-out game each, and all 100 users in every metric denominator. Freeze the model settings; don’t tune them after seeing the result. Please report HitRate@10, MRR@10, short/empty-list counts, and unsupported held-out games. Add a simple paired bootstrap interval for each model’s hit-rate difference from popularity, so we don’t oversell small differences. Run it entirely in memory. Afterward, tell me honestly what worked and what didn’t. You may save one short documentation file, scripts/scratchwork/agent-workflow-BaichuanPeng/EVALUATION.md, containing the exact runnable terminal command, measured results, and limitations. That is documentation, not a third implementation script. Please leave the two R files unchanged.


The item model found 25 of 100 hidden games, the user model found 22, and popularity found 25. Both paired hit-rate difference intervals included zero. The experiment therefore does not establish an advantage over popularity. The user model returned five empty lists, which stayed in the denominator. One hidden title had no remaining training support.

The exact documented command was replayed independently and reproduced every reported metric. Both source-file hashes stayed unchanged through evaluation; the raw dataset hash also stayed unchanged.

![Measured results and critical interpretation](screenshots/15-evaluation-results.png)

See [the exact evaluation command and measured results](EVALUATION.md). Evaluation uses the existing functions in memory; the source files remain frozen.

## What not to do

| Mistake to avoid | Evidence status | Better practice |
|---|---|---|
| Call an undocumented value “hours” or a rating | Copilot said “apparently hours,” explicitly as an inference; the wording was challenged | Inspect the schema and keep units unspecified unless a source confirms them |
| Ignore whitespace before counting duplicate game pairs | Observed data issue: 12 repeated play pairs become 15 after trimming | Audit raw and cleaned names before aggregating |
| Treat purchase events as playtime or dislike | General modeling risk; not an observed implementation failure here | Use positive play events as implicit feedback and explain exclusions |
| Assume code that works at the top level is safe to source anywhere | Actual nested-source bug reproduced and fixed | Test the documented loading behavior in a separate environment and working directory |
| Remove played games only after taking the top ten | General risk, prevented by an explicit exclusion-before-ranking check | Filter candidates first, then take the top ten |
| Use held-out plays to build similarities or popularity | General evaluation risk; not a claimed leak in the final run | Rebuild model inputs from retained pairs and verify the held-out entries are absent |
| Drop users who receive empty results | General evaluation risk | Keep all 100 users in each denominator and count empty rankings as misses |
| Claim “accurate recommendations” from a plausible example | General interpretation risk | Compare against a baseline and report uncertainty and cohort limitations |
| Present a hypothetical mistake as an observed hallucination | Evidence-integrity risk | Distinguish the actual unit inference and source-loading bug from illustrative risks |

The red interrupted command visible above the bug report in screenshot 10 was superseded by the follow-up; it is not evidence of a syntax failure. The actual source-loading failure was reproduced separately and is recorded in the quoted error and independent check.

## Use the two files

From the repository root, in R:

```r
source("scripts/scratchwork/examples/steam-agent-BaichuanPeng/user_to_item.R")
steam_data <- prepare_steam_interactions(
  "scripts/scratchwork/examples/stacy/steam-200k.csv"
)
recommend_similar_games("Dota 2", steam_data)
recommend_games_for_user("151603712", steam_data)
```

Sourcing the second file loads the shared definitions from the first. Data loading is explicit and does not run merely because a file is sourced. Results include a recommendation table and an explanation when evidence is insufficient; user results also include the selected neighbors. Scores are ranking weights, not ratings or probabilities.

Dependencies: R and Matrix. The session used R 4.5.3 and Matrix 1.7.6. The original dataset stayed unchanged, SHA-256 `2464a568e9b6b007d13d34e2e3a6c8de00e5e7443f4913155f365aaa328c2874`.

## Verification

[Independent checks](VALIDATION.txt) include exact item cosines, exact user weighted scores, deterministic ties, minimum shared-player support, filtering before top-N, real examples, invalid input, purchase-only users, preservation of leading-zero identifiers, duplicate aggregation, and nested sourcing. The initial loading failure and its correction are described above. No failures were planted for the narrative.

Screenshots cover the five stages and meaningful review checkpoints, not every keystroke. The complete interactive conversation remains in the VS Code Agents session **Steam game recommendation project guidance**.

## Screenshot index

| Step | Actual UI capture |
|---|---|
| 01 | [agent mode](screenshots/01-agent-mode.png) |
| 02 | [prompt 1 inspection](screenshots/02-prompt-1-inspection.png) |
| 03 | [prompt 1 plan](screenshots/03-prompt-1-plan.png) |
| 04 | [prompt 2 discussion](screenshots/04-prompt-2-discussion.png) |
| 05 | [cleaning agreement](screenshots/05-cleaning-agreement.png) |
| 06 | [autopilot item prompt](screenshots/06-autopilot-item-prompt.png) |
| 07 | [autopilot item checks](screenshots/07-autopilot-item-checks.png) |
| 08 | [item model complete](screenshots/08-item-model-complete.png) |
| 09 | [autopilot user prompt](screenshots/09-autopilot-user-prompt.png) |
| 10 | [real source loading bug](screenshots/10-real-source-loading-bug.png) |
| 11 | [agent fixes source loading](screenshots/11-agent-fixes-source-loading.png) |
| 12 | [two models complete](screenshots/12-two-models-complete.png) |
| 13 | [prompt 5 discussion](screenshots/13-prompt-5-discussion.png) |
| 14 | [evaluation plan and cautions](screenshots/14-evaluation-plan-and-cautions.png) |
| 15 | [evaluation results](screenshots/15-evaluation-results.png) |
