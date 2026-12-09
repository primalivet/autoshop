# swf_actions

Shared "software factory" workflows: an issue-label state machine drives a
triage → plan → build agent pipeline, and PRs get parallel agent reviews whose
verdicts aggregate into a deterministic GREEN/RED auto-merge gate.

## Issue state machine

```
new ──triage──▶ triaged ──plan──▶ planned ──build──▶ building ──▶ done
 │                                                ▲    │            (all required
 └── not viable ──────────────────────────────▶ blocked ◀──┘            checks green)
```

- `new` — human intent for change. Nothing moves labels automatically.
- `triaged` — triage agent posts a viability report (steps to reproduce for
  bugs, scope notes, ...). Not viable → the report's first line is
  `OUT-OF-SCOPE` and the issue goes to `blocked`.
- `planned` — planning agent posts an implementation plan on the issue.
- `building` — build agent implements, pushes to a branch, opens a PR whose
  body contains `Closes #<issue>`. The issue stays on `building`; the PR is
  what is under review.
- `done` / `blocked` — set by the gate. Red checks retry the build agent twice
  (tracked via `gate:red` comments on the PR); a third red run → `blocked`.

Labels are moved with `FACTORY_TOKEN` (a PAT or GitHub App token), never
`GITHUB_TOKEN`, so each move re-triggers the consuming repo's `labeled` workflow.

## PR review pipeline (`factory_verification.yml`)

Consumers add it as one more PR check next to lint/tests. Reviewers run in
parallel, each posting its full review as a PR comment marked
`<!-- factory-review:<name> -->` and emitting a strict verdict as the LAST line
of its review:

```
FACTORY-VERDICT: GREEN   # or RED; missing/malformed = RED
```

| Reviewer | Lens |
| --- | --- |
| `security` | exploitable issues, weakened guarantees |
| `adversarial` | concrete reachable failures |
| `code` | correctness, fit, test coverage |
| `comments` | comments that lie or restate code |
| `docs` | doc/behavior consistency |
| `automerge-risk` | aggregator, runs last |

All reviewers are toggle inputs (`run_*`, default true). Adding a reviewer =
new `reviewers/<name>/instructions.md` + a `run_<name>` toggle wired into the
matrix job in `factory_verification.yml`.

### automerge-risk aggregator

The `automerge-risk` reviewer runs after all others and reads:
- `/tmp/verdicts.md` — mechanical verdicts from artifacts (authoritative)
- `/tmp/factory-reviews.md` — each reviewer's latest PR comment
- the diff and PR head

Default policy is strict: any RED reviewer ⇒ RED, uncertain ⇒ RED. Its comment
carries the `factory-review:automerge-risk` marker and is excluded from its own
future context.

### Wire-up for auto-merge

1. Repo settings → Pull Requests → **Allow auto-merge**.
2. Branch protection → require status check **`Factory automerge risk / risk`**
   (plus your own required CI; other agent reviews can stay advisory).
3. Enable auto-merge on the PR (`gh pr merge --auto`).

GREEN ⇒ check green ⇒ GitHub merges. RED ⇒ check red ⇒ merge held.

## Gate (`gate.yml`)

Runs on PRs, watches **required** checks (`gh pr checks --required --watch`),
finds the issue via the first `#<number>` in the PR body, and moves
`building → done` on green. On red: counts prior `gate:red` comments — under 2
it comments `gate:red` and re-labels the issue `building` (which re-runs the
build agent via the state machine); at 2 prior failures it sets `blocked`.

## Consuming repo setup

Copy the three files from [`templates/`](templates/) into the repo's
`.github/workflows/`, then set repository secrets:

- `FACTORY_TOKEN` — PAT or GitHub App token with `repo` and `workflow` scopes
- `MODEL_API_KEY` — key for the model backend the agents use

The gate must **not** be a required check (it waits on required checks and
would wait on itself), and at least one other check must be required for it to
observe.

## Agent placeholders

The workflows deliberately contain `placeholder` agent steps with an explicit
I/O contract documented in each step (see `triage.yml`, `plan.yml`,
`build.yml`, `reviewer.yml`, `automerge_risk.yml`). The label moves, verdict
parsing, comment formatting, retry counting, and aggregation are all real and
tested by the contract; swap the placeholders for your agent invocation.

## Layout

```
.github/workflows/
  orchestrate.yml            label → stage routing (workflow_call)
  triage.yml                 new → triaged | blocked
  plan.yml                   triaged → planned
  build.yml                  planned/building → agent + PR
  gate.yml                   PR checks → done | retry | blocked
  factory_verification.yml   parallel reviewers + aggregate verdict
  reviewer.yml               one reviewer: agent → verdict → PR comment
  automerge_risk.yml         aggregator → merge-safe check
reviewers/<name>/instructions.md
templates/                   files to copy into consuming repos
```
