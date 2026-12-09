# swf_actions

Shared GitHub Actions workflows that run a software factory. A label on an issue starts a triage, plan, and build pipeline. Pull requests from that pipeline get parallel agent reviews, and one aggregated check decides whether GitHub can auto-merge.

## How the issue pipeline works

An issue moves through five labels. A human creates the issue with the `new` label. Every later move happens automatically, and each move re-runs the `orchestrate` workflow in the consuming repo.

- `new` — human intent for a change. Nothing runs until a human adds this label.
- `triaged` — the triage agent posts a viability report on the issue, such as reproduction steps for a bug. If the issue is not viable, the report starts with the line `OUT-OF-SCOPE` and the issue moves to `blocked` instead.
- `planned` — the planning agent posts an implementation plan on the issue.
- `building` — the build agent implements the plan, pushes to a branch, and opens a pull request whose body contains `Closes #<issue number>`.
- `done` or `blocked` — set by the gate workflow, never by the build agent.

There is no review label on issues. The pull request is what gets reviewed.

Labels are moved with the `FACTORY_TOKEN` secret (a personal access token or GitHub App token), never the default `GITHUB_TOKEN`. Events caused by the default token do not trigger new workflow runs, so using it would stall the pipeline.

## How the review pipeline works

The consuming repo runs `verification` as one more pull request check, next to its lint and test workflows. Each reviewer is an agent that examines the pull request and posts its full review as a comment. Reviewers run in parallel.

- `security` — exploitable issues and weakened guarantees
- `adversarial` — concrete, reachable failures
- `code` — correctness, fit, and test coverage
- `comments` — comments that are wrong or restate the code
- `docs` — documentation that contradicts the change
- `automerge-risk` — an aggregator that runs last

Every reviewer ends its review with a verdict on the last line: `FACTORY-VERDICT: GREEN` or `FACTORY-VERDICT: RED`. A missing or malformed verdict counts as RED, so a chatty model cannot fake a pass.

The `automerge-risk` reviewer reads three inputs: the mechanical verdicts (passed between jobs as artifacts), each reviewer's latest comment (the pull request itself is the message bus), and the diff. Its policy is strict: any RED verdict means RED, and uncertainty means RED. Its own check is the one you make required for auto-merge.

## How the gate works

The `gate` workflow runs on pull requests, waits for all required checks, and finds the linked issue by the first `#<number>` reference in the pull request body.

- All required checks pass: the issue moves from `building` to `done`.
- Checks fail for the first or second time: the gate comments `gate:red` on the pull request and moves the issue back to `building`, which re-runs the build agent.
- Checks fail a third time: the issue moves to `blocked`, and a human takes over.

The gate must not be a required check itself. It waits on required checks and would end up waiting on itself.

## How to use the factory in a repository

1. Copy the three files from [`templates/`](templates/) into your repo under `.github/workflows/`.
2. Set two repository secrets:
   - `FACTORY_TOKEN` — a token with `repo` and `workflow` scopes
   - `MODEL_API_KEY` — a key for the model backend your agents use
3. In `product-pr-verification.yml`, set the `model` input. Use `model_map` to give a single reviewer a different model, and the `run_*` inputs to turn reviewers on or off.
4. To enable auto-merge, allow auto-merge in the repo settings, make `Verification automerge risk / risk` a required check in branch protection, and enable auto-merge on the pull request.

## How the agent placeholders get replaced

Each workflow that needs a model contains a step marked `placeholder`. The step body documents its contract: which files it reads, which model variable it gets, and which file it must write. Replace the placeholder with your agent invocation. The surrounding machinery (label moves, verdict parsing, comment formatting, retry counting, aggregation) is complete.

## File layout

- `.github/workflows/orchestrate.yml` — public. Routes a label move to the right stage.
- `.github/workflows/verification.yml` — public. Parallel reviewers plus the aggregated verdict.
- `.github/workflows/gate.yml` — public. Watches required checks and closes the loop on the issue.
- `.github/workflows/internal/` — partials called by the public workflows: `triage.yml`, `plan.yml`, `build.yml`, `reviewer.yml`, `automerge_risk.yml`.
- `.github/workflows/internal/reviewers/<name>/instructions.md` — one prompt per reviewer.
- `templates/` — the three files to copy into a consuming repo.

Adding a reviewer takes two steps: create `internal/reviewers/<name>/instructions.md`, and add a `run_<name>` toggle input wired into the matrix job in `verification.yml`.
