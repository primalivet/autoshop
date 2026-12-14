# autoshop

Shared GitHub Actions workflows that run a software factory. A label on an issue starts a triage, plan, and build pipeline. Pull requests from that pipeline get parallel agent reviews, one deterministic oracle check, and an aggregated verdict that decides whether GitHub can auto-merge.

## How the issue pipeline works

An issue moves through five labels. A human creates the issue with the `new` label. Every later move happens automatically, and each move re-runs the `orchestrate` workflow in the consuming repo.

- `new` — human intent for a change. Nothing runs until a human adds this label.
- `triaged` — the triage agent posts a viability report on the issue, such as reproduction steps for a bug. If the issue is not viable, the report starts with the line `OUT-OF-SCOPE` and the issue moves to `blocked` instead.
- `planned` — the planning agent posts an implementation plan on the issue.
- `building` — the build agent implements the plan, pushes to a branch, and opens a pull request whose body contains `Closes #<issue number>`.
- `done` or `blocked` — set by the gate workflow, never by the build agent.

There is no review label on issues. The pull request is what gets reviewed.

The factory acts on GitHub only as a GitHub App, never with the default `GITHUB_TOKEN`. Events caused by the default token do not trigger new workflow runs, so a label move or a push made with it would stall the pipeline. Every factory workflow sets `permissions: {}`, so the default token has no access and anything that falls back to it fails loudly.

Set `FACTORY_APP_ID` and `FACTORY_APP_PRIVATE_KEY` from a GitHub App installed on the repo. Each job mints its own installation token, so commits, PRs, and comments are attributed to the app's bot account. App tokens cannot cross a job boundary (the runner drops job outputs that match a masked secret), which is why the factory mints per job rather than accepting a pre-minted token.

Each token gets only the permissions its job needs:

- The factory's own steps (posting comments, moving labels, enabling auto-merge, watching checks) use a token scoped to exactly those calls.
- Agents get a separate token. It is read-only for triage, plan, review, and risk analysis. For build it can push and open pull requests, but it has no workflows permission, so a build agent cannot change files under `.github/workflows/`.
- Checkouts never save a token in the repo's git config. The build agent pushes through `gh`'s git credential helper, which reads the agent token from the environment.
- App tokens expire after one hour. The build and gate jobs can run for up to an hour, so each mints a fresh token after its long step (the agent run, or watching checks).

## How the review pipeline works

The consuming repo runs `verification` as one more pull request check, next to its lint and test workflows. The reviewers are agents; they run in parallel and each posts its full review as a comment.

- `security` — exploitable issues and weakened guarantees
- `adversarial` — concrete, reachable failures
- `code` — correctness, fit, and test coverage
- `comments` — comments that are wrong or restate the code
- `docs` — documentation that contradicts the change
- `automerge_risk` — an aggregator that runs last

Every reviewer ends its review with a verdict on the last line: `FACTORY-VERDICT: GREEN` or `FACTORY-VERDICT: RED`. A missing or malformed verdict counts as RED, so a chatty model cannot fake a pass.

The `automerge_risk` reviewer reads three inputs: the mechanical verdicts (passed between jobs as artifacts, oracle included), each reviewer's latest comment (the pull request itself is the message bus), and the diff. Its policy is strict: any RED verdict means RED, and uncertainty means RED. Its own check is the one you make required for auto-merge.

## Oracles

Model reviewers judge; oracles decide on facts. An oracle is a scripted check driven by config, with no model in the loop, so its result is fully reproducible.

The oracle is opt-in. The consuming repo sets `run_oracle: true` in its verification workflow, alongside the reviewer toggles. Its config is the `oracle_config` input, and the commented example in [`templates/factory_verification.yml`](templates/factory_verification.yml) is the starting point. An oracle that runs without a config fails with an error rather than passing silently.

```yaml
oracles:
  codeowners:
    enabled: true
    bypass_label: oracle-bypass
  protected_paths:
    enabled: true
    paths:
      - ".github/workflows/**"
    bypass_label: oracle-bypass
```

Two oracles ship today, and both report exactly which file and which rule triggered them:

- `codeowners` — if the repo has a CODEOWNERS file, any changed file that an owner claims must be approved. Matching follows the same rules GitHub uses: later entries in the file win, a pattern ending in `/` covers the whole directory, and a pattern without a slash matches the file name anywhere.
- `protected_paths` — plain glob patterns, such as the workflow directory and the oracle config itself. Protecting those files means weakening the factory is itself a protected change. Because the oracle config lives inside the consumer's workflow file, changing it also touches a protected path, so the oracle guards its own configuration.

When an oracle fails, the check fails and the comment on the pull request lists every trigger: the file, the rule, and the owners. Nothing needs a model to explain.

A human can add the bypass label from the config (by default `oracle-bypass`) to the pull request. The oracle then passes and posts an audit comment saying the bypass happened, so every bypass leaves a trace. Adding the label also re-runs verification and the gate, because the consumer templates listen for it.

## How the gate works

The `gate` workflow runs on pull requests, waits for all required checks, and finds the linked issue by the first `#<number>` reference in the pull request body.

- All required checks pass: the issue moves from `building` to `done`.
- The oracle failed: the issue moves straight to `blocked`. An oracle failure is a policy question only a human can answer, so the gate skips the retries that would otherwise run for nothing.
- Other checks fail for the first or second time: the gate comments `gate:red` on the pull request and moves the issue back to `planned`, which re-runs the build agent (the issue goes back to `building` when that stage starts).
- Other checks fail a third time: the issue moves to `blocked`, and a human takes over.

The gate must not be a required check itself. It waits on required checks and would end up waiting on itself.

## How to use the factory in a repository

1. Copy the two files from [`templates/`](templates/) into your repo under `.github/workflows/`.
2. Set repository secrets:
   - `FACTORY_APP_ID` + `FACTORY_APP_PRIVATE_KEY` — from a GitHub App installed on the repo (the factory's bot identity). Grant the App these repository permissions: Contents (read and write), Issues (read and write), Pull requests (read and write), Checks (read), and Commit statuses (read). A job that asks for a permission the App lacks fails when it mints its token.
   - `MODEL_API_KEY` — a key for the model backend your agents use
3. In `factory_verification.yml` and `factory_build.yml`, set the `model` input. Override the default agent with `agent_command` (see [Agents](#agents)), use `model_map` for a per-reviewer model, and the `run_*` inputs to turn reviewers on or off.
4. Set `run_oracle: true` to switch on the oracle check, and pass an `oracle_config` with the protections you want.
5. To enable auto-merge, allow auto-merge in the repo settings and make the `verify / automerge_risk / risk` check required in branch protection. The build agent then enables auto-merge on every PR it opens; if auto-merge is not allowed in the repo, that step fails harmlessly and nothing changes. With the verdict required, the PR merges only when all reviewers are green. Make the `verify / oracle / oracle` check required too if an oracle failure should hold the merge.

## Agents

Every stage that needs intelligence runs through one seam. The factory prepares the context and runs a command; the command is a program the consumer controls. Workflow facts arrive as environment variables, so the contract is small and does not grow with use cases.

By default the command is the factory's own agent, [`harness.py`](.github/actions/agent/harness.py), which lives next to the action. It needs `model` (and the `MODEL_API_KEY` secret) set by the consumer, calls an OpenAI-compatible endpoint, and handles every assignment except `build` — an agent that writes code is inherently the consumer's, so the default `build` fails with an error saying so.

| Environment variable | Contents |
| --- | --- |
| `ASSIGNMENT` | `triage`, `plan`, `build`, `review`, or `risk_analysis` |
| `REVIEWER` | the reviewer lens, when the assignment is `review` or `risk_analysis` |
| `PR_NUMBER` / `ISSUE_NUMBER` | where the event came from |
| `MODEL` / `MODEL_API_KEY` / `MODEL_API_BASE` | model name, key, and an OpenAI-compatible base URL |
| `GH_TOKEN` | a GitHub App token for `gh` and `git` calls: read-only, except for `build`, where it can push and open pull requests |
| `FACTORY_ISSUE_JSON` | path to the issue's title, body, comments, labels |
| `FACTORY_PR_DIFF` | path to the pull request diff |
| `FACTORY_CONTEXT` | path to extra context (reviewer verdicts and comments for `risk_analysis`) |
| `FACTORY_OUTPUT` | path where the agent writes its report |

Output rules, the only ones the machinery depends on:

- `triage` writes a report whose first line is `OUT-OF-SCOPE` when the issue is not viable.
- `review` and `risk_analysis` write a report whose last line is `FACTORY-VERDICT: GREEN` or `FACTORY-VERDICT: RED`; missing or malformed counts as RED.
- `build` prints one final stdout line `pr_number=<n>`.
- A nonzero exit code fails the stage.

Override by passing a command as a JSON array, executed directly with no shell:

```yaml
agent_command: '["python3", ".github/factory/agent.py"]'
```

Per-assignment overrides (a different command for `review` only, for example) are a planned addition; today one command serves every assignment, and the script dispatches on `ASSIGNMENT`.

[`templates/agent_skeleton.py`](templates/agent_skeleton.py) is the starting point for such a script: it reads the environment, dispatches on `ASSIGNMENT`, and documents the output rules. Commands always run from the consumer repo's default-branch checkout, never from a pull request head, so a PR cannot replace the code that runs with the agent token in its environment. A custom review agent that wants the full PR tree can fetch it itself; the diff file is provided either way.

## File layout

- `.github/workflows/orchestrate.yml` — public. Routes a label move to the right stage.
- `.github/workflows/verification.yml` — public. Parallel reviewers, the oracle, the aggregated verdict, and the gate that watches required checks and closes the loop on the issue.
- `.github/workflows/{orchestrate_triage,orchestrate_plan,orchestrate_build,verification_reviewer,verification_oracle,verification_automerge_risk}.yml` — partials, prefixed by the public workflow that calls them. GitHub requires reusable workflows to sit directly in `.github/workflows/`, so they live at the top level and are callable only via `workflow_call`.
- `.github/actions/agent/` — the agent seam: context prep, command execution, env contract.
- `.github/actions/agent/` — the agent seam: `action.yml` (context prep and command execution), `harness.py` (the default agent), and `prompts/` (one flat prompt file per assignment and reviewer lens, prefixed by intended use: `issue_triage.md`, `review_security.md`, ...).
- `templates/` — the two workflow files to copy into a consuming repo, plus `agent_skeleton.py` for writing your own agent.

Adding a reviewer takes two steps: create `.github/actions/agent/prompts/review_<name>.md`, and add a `run_<name>` toggle input wired into the matrix job in `verification.yml`.
