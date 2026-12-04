Vignette on collaborating with an AI coding agent to develop a Steam game recommendation system; created as a class project for PSTAT 197A in Fall 2026.

## Contributors

Stacy Callahan, Lily Nishizawa, Baichuan Peng, Kevin Size Wu

## Vignette abstract
This vignette explores the use of AI coding agents in data science through the development of a Steam game recommendation system using player playtime data. Rather than manually writing the entire project, we demonstrate how to collaborate with an AI coding agent throughout the software development process, from initial planning and data exploration to model implementation, testing, and evaluation. Using VSCode and Copilot, we guide the agent through two recommendation tasks: item-to-item recommendations, which suggest games based on a selected game, and user-to-item recommendations, which suggest games a particular user has not played. Along the way, we demonstrate how to write effective prompts, break complex tasks into manageable stages, review AI-generated code, and verify results. The vignette also discusses the benefits and limitations of agentic coding, emphasizing the importance of human oversight when using AI tools to develop reproducible and reliable data science projects.

## Repository contents

- `data/`: The source Steam dataset and generated processed interaction data.
- `scripts/`: Annotated R scripts for data preparation, both recommenders, example outputs, evaluation, and the complete reproducible pipeline.
- `tests/`: Focused checks for the item-to-item and user-to-item recommenders.
- `outputs/`: Generated tables and figures, including example recommendations and evaluation results.
- `img/kevin-wu/`: Screenshots documenting the planning, implementation, debugging, and evaluation workflow.
- `workflow/`: The prompts used in the case and the group's original workflow instructions.
- `archive-scratchwork/`: Archived exploratory work; not needed to run the primary vignette.
- `vignette.html`: The rendered primary step-by-step teaching document.
- `vignette.Rmd`: The teaching document's editable source.
- `vignette-copilot-agent.Rproj`: RStudio project file.

## Use

Open the repository root as the project folder. The scripts use paths relative to this directory. R and the `Matrix` package are required. To regenerate processed data, example recommendations, and evaluation outputs, run:

```sh
Rscript scripts/run_all.R
```

To run the focused recommender checks:

```sh
Rscript tests/test_item_item_recommender.R
Rscript tests/test_user_item_recommender.R
```

The evaluation is a seeded random holdout of historical interactions, not a temporal test or a measure of future-prediction performance. See the vignette and generated methodology notes for details.

## Vignette Presentation Slide Deck
https://docs.google.com/presentation/d/1s19tpPJq30BPCsjc78gZub7MEwjRK8H7dnpzuFB04Jc/edit?usp=sharing

## References

- [GitHub Copilot Agent mode](https://docs.github.com/en/copilot/how-tos/copilot-in-your-ide/use-copilot-agents/use-agent-mode)
- [GitHub Copilot prompt engineering](https://docs.github.com/en/copilot/concepts/prompting-and-context/prompt-engineering)
- [Evaluating the Usability of AI Programming Assistants](https://tianyi-zhang.github.io/files/chi2022-lbw-copilot.pdf)
- [The Impact of AI on Developer Productivity: Evidence from GitHub Copilot](https://arxiv.org/pdf/2306.05153)
