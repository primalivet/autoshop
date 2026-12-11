# Review aggregate 01 + 02

The two review rounds produced 302 findings. After removing duplicates, 144 unique findings remain: 4 critical, 15 high, 37 medium, 70 low and 18 info. Verification against the code found no outright false positives among the critical and high rows. Across all rows, 1 is likely false and 2 are partly false. 8 depend on GitHub runtime behavior that reading the code cannot prove, and 5 are style calls.

The four critical findings, all confirmed:

- **A-001:** retry pushes use `GITHUB_TOKEN`, so they start no workflows and the gate retry loop stalls.
- **A-002:** any issue commenter can steer a build agent that holds a write token and gets auto-merge.
- **A-003:** a crashed reviewer drops out of the vote, so the roll-up fails open (a failure ends in "pass").
- **A-004:** on `pull_request`, the PR's own copy of the workflow decides its checks, including the agent command and the oracle config.

## How duplicates were removed

- Findings that describe the same defect are one row, even when the reports worded them differently or cited a nearby line.
- Findings at the same location that describe different defects stay separate. For example, A-001 (pushes start no workflows) and A-022 (the persisted token is readable by the agent) both point at `action.yml:48`.
- Each row keeps the clearest wording from its group. The brackets list every source ID: `01`/`02` is the round, then `N`/`S`/`C` for naming, security or correctness.
- Severity is the highest any source gave. When the sources disagreed, the cell shows every rating, for example *(rated high/medium)*.

## Counts

| severity | unique findings |
| --- | --- |
| critical | 4 |
| high | 15 |
| medium | 37 |
| low | 70 |
| info | 18 |
| **total** | **144** |

## All unique findings

| location | severity | description (max 2 lines) | suggestion | suggestion confidence |
| --- | --- | --- | --- | --- |
| `.github/actions/agent/action.yml:48:1` | critical *(rated critical/high/low/info)* | **A-001** [02C-05 · 01C-01 · 02S-35 · 02C-40] Checkout saves `github.token` as the git credential. Build agents that `git push` therefore push as `GITHUB_TOKEN`, which starts no `synchronize` runs, so retries are never re-verified and the issue sits on `building`. This contradicts README:17-19. | Pass `token: ${{ env.GH_TOKEN }}` to `actions/checkout` in the composite. A GitHub App that pushes workflow files also needs the `workflows` permission. | medium |
| `.github/workflows/orchestrate_build.yml:67:11` | critical *(rated critical/high/medium)* | **A-002** [01S-01 · 02S-03 · 01S-18] The build agent gets a write token (often `workflow` scope) while reading issue text from any commenter. Prompt injection can make it push malicious code or workflow files, then auto-merge is enabled on its PR. | Give the build agent a token without `workflows` permission; require a human approval (CODEOWNERS review) for merges; filter issue input to trusted authors; never enable auto-merge on PRs that touch `.github/`. | medium |
| `.github/workflows/verification.yml:175:1` | critical *(rated critical/high/medium)* | **A-003** [02C-01 · 01C-04 · 01S-09 · 02S-13] The roll-up counts only verdict files that exist. A reviewer that crashed (model error, oversized diff, timeout) uploads nothing and is skipped, so the aggregate can be GREEN. The same gap exists in `automerge_risk` (`verification_automerge_risk.yml:65`). | Build the expected reviewer list from `needs.matrix.outputs.reviewers` (plus oracle and risk when enabled). Treat each missing `verdict.txt` as RED. Also fail when `needs.*.result` is `cancelled` or `failure` without an artifact. | high |
| `templates/factory_verification.yml:4:1` | critical *(rated critical/high)* | **A-004** [02C-09 · 01S-02] On `pull_request`, GitHub runs the workflow file from the PR. A PR can set `run_oracle: false`, delete a protected pattern, or change `agent_command`, and the skipped oracle job counts as passing. README:57 and README:117 claim the opposite. | Run verification on `pull_request_target` (the base-branch workflow file). Keep the PR checkout data-only (see C-07). Correct the README claims. | medium |
| `.github/actions/agent/action.yml:107:9` | high *(rated high/medium/low)* | **A-005** [01S-04 · 01S-16 · 02S-20] `env=os.environ` hands the agent and all its children every env var: `GH_TOKEN`, `MODEL_API_KEY`, `GITHUB_ENV`/`GITHUB_PATH` paths. A tool-using agent can print, send, or misuse them. | Build an explicit allow-list env for the child process; drop `MODEL_API_KEY` and `GH_TOKEN` per assignment; never expose `GITHUB_ENV`/`GITHUB_PATH`/`GITHUB_OUTPUT`. | high |
| `.github/actions/agent/action.yml:91:9` | high *(rated high/medium)* | **A-006** [01S-03 · 02S-02 · 02S-10] Every agent, including triage, plan and read-only reviewers, receives the full factory token. Job `permissions:` blocks limit only `GITHUB_TOKEN`, so `contents: read` in reviewer jobs protects nothing. | Pass no `GH_TOKEN` to non-build agents (context is already fetched in "Prepare context"); post comments in a separate step. For build, mint a narrower token. | high |
| `.github/actions/agent/prompts/review_code.md:3:1` | high *(rated high/medium/low)* | **A-007** [01C-20 · 02C-17 · 02N-02 · 01N-07 · 02S-16 · 02N-03 · 01N-08] Every review prompt tells the model to read `/tmp/pr.diff`, write `review.md` and use "working tree = PR head". `harness.py:140` says it may run `gh`. The default agent is one chat call with no tools; the diff is in the message and the workspace is the default branch. | Rewrite the prompts for the default harness: the diff is in the message, reply with the review text, and end with the verdict line. | high |
| `.github/workflows/orchestrate_build.yml:59:1` | high *(rated high/medium)* | **A-008** [02S-04 · 01C-23 · 01N-11 · 02C-20 · 01S-17 · 02N-06] Partials call `primalivet/autoshop/.github/actions/agent@main` (also `orchestrate_plan.yml:51`, `orchestrate_triage.yml:51`, `verification_reviewer.yml:61`, `verification_automerge_risk.yml:93`). A consumer who pins the workflow to a SHA still runs whatever `main` holds, with all their secrets. | Pin nested `uses:` to a full commit SHA in each release. Tell consumers to pin `templates/*.yml:15/18` to a SHA. | high |
| `.github/workflows/verification.yml:131:5` | high *(rated high/medium/low)* | **A-009** [01C-03 · 01N-02 · 02C-10 · 02S-27 · 01S-10] `automerge_risk` needs only `review`, not `oracle`, so it can start before the oracle artifact exists. With zero reviewers it always does. The required risk check can go GREEN while the oracle is RED. | Use `needs: [review, oracle]` (keep `always()`). | high |
| `.github/workflows/verification.yml:218:11` | high *(rated high/medium)* | **A-010** [01C-07 · 02C-06 · 01S-13 · 02S-11] The gate runs on every PR and takes the first `#<digits>` anywhere in the body. A human PR saying "see #42" with red CI relabels issue 42 `planned`, which starts the build agent on it. PRs without a `#n` get a red gate. | Act only on factory PRs (marker or branch prefix). Parse `(Closes\|Fixes\|Resolves) #n`, and require the issue to carry `building` or `blocked` before changing labels. | high |
| `.github/workflows/verification.yml:235:1` | high | **A-011** [02C-04 · 01C-06] The gate starts at the same moment as the checks it waits on. Required checks that are not reported yet (matrix reviewer jobs, later `needs` jobs, external CI) are invisible, so it can exit green or hit "no required checks". | Add `needs: verdict` and `if: always()` to the gate. Before `--watch`, poll until every context in the branch protection required list (`gh api repos/{r}/branches/{b}/protection/required_status_checks`) is present. | medium |
| `.github/workflows/verification_oracle.yml:138:1` | high | **A-012** [02S-05 · 01S-08] The bypass label is honored whoever applied it. The build agent's FACTORY_TOKEN can add `oracle-bypass`, or remove `oracle-failed`, and that labeled event re-runs verification. | Look up who applied the label in the issue events API. Accept it only from an allowlist of humans, never from the factory bot. | medium |
| `.github/workflows/verification_oracle.yml:211:17` | high | **A-013** [01C-02 · 01N-01 · 02C-02 · 02N-01] The oracle uploads `oracle-verdict.txt`, but the aggregators glob `verdict-*/verdict.txt` (`verification.yml:175`, `verification_automerge_risk.yml:65`). The oracle verdict is never counted. This contradicts README:34. | Write the file as `verdict.txt` (e.g. `cp /tmp/oracle-verdict.txt verdict.txt`) and upload that. | high |
| `.github/workflows/verification_oracle.yml:44:16` | high *(rated high/medium)* | **A-014** [01C-12 · 02C-08 · 01S-07 · 02S-06 · 01N-03] CODEOWNERS is read from the PR head checkout (line 100). A PR that deletes or edits CODEOWNERS and also edits an owned file passes the codeowners oracle. GitHub uses the base branch's file. | Read CODEOWNERS from the base branch (`git show origin/<base>:<path>`), and keep the PR-head checkout only for the changed-file list. | high |
| `.github/workflows/verification_oracle.yml:54:124` | high *(rated high/medium/low)* | **A-015** [01N-42 · 02N-40 · 02C-38 · 02N-24 · 01C-17] The error tells users to copy from `templates/product-pr-verification.yml`, which does not exist. Same stale name at :52 and in the input description at verification.yml:58. | Replace with `templates/factory_verification.yml` in all three places. | high |
| `.github/workflows/verification_oracle.yml:61:1` | high | **A-016** [02S-01 · 01S-06 · 02C-07] `python3 -c 'import yaml'` (`:61`) and `python3 -` (`:73`) run with the PR head as their working directory. A PR file `yaml.py` or `fnmatch.py` runs as code: it can force GREEN, or hijack `gh` via `GITHUB_PATH` to steal `GH_TOKEN`. | Check the PR out into a subdirectory (`path: pr`) with `persist-credentials: false`. Run Python as `python3 -I` from `$RUNNER_TEMP`. Better: drop the checkout and read files through the API. | high |
| `.github/workflows/verification_reviewer.yml:89:1` | high *(rated high/medium)* | **A-017** [02C-03 · 01C-05] The upload step runs after "Post review comment". If the report is missing (custom agent exits 0 without one), `cat ""` fails, the upload is skipped, and the RED verdict is lost (then C-01 applies). The same order appears in `verification_automerge_risk.yml:122`. | Upload the artifact right after "Extract verdict" with `if: always() && steps.verdict.outputs.verdict != ''`. Guard the comment step with `[ -s "$REPORT" ]`. | high |
| `README.md:34:110` | high | **A-018** [01N-43] README says the mechanical verdicts reach `automerge_risk` "oracle included", and README.md:82 says requiring that one check is enough. Because of N-01 and N-02 an oracle RED does not hold auto-merge. | Fix N-01 and N-02; until then, tell users to also require `verify / oracle / oracle`. | high |
| `README.md:78:4` | high *(rated high/medium)* | **A-019** [01S-05 · 02S-08] README asks for a classic PAT with `repo` and `workflow` scopes. That token can write to every repo the human can, so a leak or injected agent reaches far beyond this repo. | Recommend the GitHub App only; if a PAT is needed, a fine-grained PAT limited to this repo with issues, PRs and contents permissions, and no workflows permission. | high |
| `.github/actions/agent/action.yml:25:3` | medium | **A-020** [02N-04 · 01N-04] One concept has two names. The public workflows call it `agent_command` (`orchestrate.yml:22`, `verification.yml:47`). The action and all 5 partials call it `command`. `harness.py:51,170` tell users to set `agent_command`. | Rename the action and partial input to `agent_command`. | medium |
| `.github/actions/agent/action.yml:48:1` | medium *(rated medium/low/info)* | **A-021** [02S-17 · 01S-32 · 02S-25] Third-party actions are pinned to tags: `checkout@v4`, `create-github-app-token@v1` (which receives the private key), `upload/download-artifact@v4`. A moved tag runs new code with the secrets. | Pin to full commit SHAs and let Dependabot update them. | high |
| `.github/actions/agent/action.yml:48:5` | medium | **A-022** [01S-15 · 02S-07] `actions/checkout` persists `GITHUB_TOKEN` in `.git/config`, readable by the agent. The build agent's `git push` uses it, not the factory token, which also mixes identities. | Set `persist-credentials: false` here and in `verification_oracle.yml:42`; let the build agent configure its own push credential explicitly. | medium |
| `.github/actions/agent/action.yml:63:11` | medium | **A-023** [01C-28] `gh pr diff` fails on large PRs (HTTP 406). The harness also sends the whole diff, so big diffs overflow the model context (HTTP 400). Either way the reviewer crashes and C-04 hides it. | Fall back to the files API and cut the diff to a size limit with a note. | medium |
| `.github/actions/agent/harness.py:107:1` | medium | **A-024** [02C-16 · 01C-19] `extract_verdict` takes the last verdict found anywhere in the text, then moves it to the last line. "FACTORY-VERDICT: GREEN" followed by a paragraph of problems becomes a pass, which contradicts README:32. | Check only the last non-empty line of the model output. Use RED when that line is not exactly a verdict. | high |
| `.github/actions/agent/harness.py:26:1` | medium *(rated medium/low)* | **A-025** [01S-20 · 02S-23] Issue text and private diffs go to a third-party model API by default. `MODEL_API_BASE` is not checked for `https://`, so the key could go out in clear text. | Make the endpoint an explicit required choice; reject non-https bases; document the data flow. | high |
| `.github/workflows/orchestrate_build.yml:43:9` | medium | **A-026** [02C-21] `if: env.FACTORY_APP_ID != ''` reads an env var defined on the same step. GitHub documents job-level env for this pattern. If the step's own env is not visible to its `if`, the App token is never minted and calls run on an empty `FACTORY_TOKEN`. The same pattern is in all 7 jobs. | Move `FACTORY_APP_ID: ${{ secrets.FACTORY_APP_ID }}` to job-level `env:`. | high |
| `.github/workflows/orchestrate_build.yml:46:1` | medium *(rated medium/low)* | **A-027** [02S-09 · 01S-21] `create-github-app-token` runs without `permission-*` inputs in every job (`orchestrate_plan.yml:45`, `orchestrate_triage.yml:45`, `verification.yml:206`, partials). Each token carries all app permissions. | Add per-job `permission-issues`, `permission-pull-requests`, `permission-contents` inputs (supported in recent v1 and in v2). | medium |
| `.github/workflows/orchestrate_build.yml:56:1` | medium | **A-028** [02C-19 · 01C-21] Any stage failure (model error, missing `model`, an agent crash) leaves the issue on `new`, `triaged`, or `building` with no comment. A build failure after "Enter building" leaves no PR, so the gate never runs. | Add an `if: failure()` step to each stage that comments the run URL and moves the issue to `blocked`. | high |
| `.github/workflows/orchestrate_build.yml:75:11` | medium *(rated medium/low)* | **A-029** [01S-14 · 01C-24] `pr_number=` is taken from anywhere in agent stdout. A coding agent that echoes issue text can be steered to name any PR, which then gets auto-merge enabled at line 91. | Read the PR number from a dedicated output file; verify the PR author is the factory and the body references this issue before `gh pr merge --auto`. | high |
| `.github/workflows/orchestrate_build.yml:91:1` | medium *(rated medium/low)* | **A-030** [02C-22 · 01C-42] `--merge` fails, silently because of `\|\| true`, in repos that allow only squash or rebase. When the PR has no required checks, `gh pr merge --auto` can merge right away, before any review. | Read the allowed merge methods from the repo settings. Enable auto-merge only after confirming the `automerge_risk` check is required. | medium |
| `.github/workflows/orchestrate_plan.yml:68:11` | medium | **A-031** [01S-19] Model reports are posted verbatim. They can carry `@mentions`, phishing links, fake `factory-review` markers, or a secret the agent read from its env. | Strip HTML comments and `@` mentions from agent output before posting; run a secret scan on the report. | medium |
| `.github/workflows/orchestrate_triage.yml:69:1` | medium *(rated medium/low)* | **A-032** [02C-18 · 01C-25] Out-of-scope detection needs `OUT-OF-SCOPE` at column 0 of line 1. Models often write `**OUT-OF-SCOPE**`, a code fence, or a blank line first, so a non-viable issue moves on to plan and build. | Normalize in the harness: strip leading blank lines and markdown markers, and if the first real line contains `OUT-OF-SCOPE`, rewrite it to exactly that. | medium |
| `.github/workflows/verification.yml:198:3` | medium | **A-033** [02C-11 · 01N-10 · 01C-08] There is no `concurrency` group on verification or the template. Two pushes or a bypass re-run start parallel gates that watch the same head. Both post `gate:red` and flip labels, doubling retries or racing `done` against `blocked`. | Add `concurrency: {group: factory-pr-${{ inputs.pr_number }}, cancel-in-progress: true}` to the gate job (or to the template). | medium |
| `.github/workflows/verification.yml:200:5` | medium *(rated medium/low)* | **A-034** [01C-10 · 02C-27] The gate timeout (60 min) equals reviewer (30) plus risk (30) without queue time. When the gate times out, no label moves and the issue sits in `building`. | Raise it to at least 120 min, or keep it once C-06 makes the gate start after `verdict`. Add a failure step that moves the issue to `blocked`. | medium |
| `.github/workflows/verification.yml:268:1` | medium | **A-035** [02C-13 · 01C-11] The gate trusts the `oracle-failed` label. The comment says the label "is always present", but that holds only if the oracle is a required check. README:82 makes that optional, and a stale label from an earlier commit can also block. | Read the oracle job's verdict or check-run conclusion for the head SHA instead of a label, or document that the oracle check must be required. | medium |
| `.github/workflows/verification.yml:274:11` | medium | **A-036** [01C-09 · 02C-12] The retry count is per PR and counts any comment whose body is exactly `gate:red`, from anyone. An agent that opens a new PR per retry loops forever. Any commenter can force a block early. | Count retries on the issue, or with a label counter. Filter comments by the factory bot's login. | medium |
| `.github/workflows/verification.yml:281:13` | medium *(rated medium/low)* | **A-037** [02N-45 · 01N-47 · 01S-22 · 02S-28] The retry marker `gate:red` is a visible bare comment with no `🏭` and no hidden marker (C13). Anyone who types `gate:red` changes the retry count (:275). | Post `🏭 Required checks failed, retry N of 2` plus `<!-- factory-gate:red -->`. Count by marker. Update `README.md:69`. | medium |
| `.github/workflows/verification.yml:66:9` | medium | **A-038** [02N-09 · 01N-09] `MODEL_API_KEY` is `required: true` here. It is `required: false` in the other 6 declarations, and `setup_playground.sh:13` says stub agents do not need it. | Make it `required: false`, as everywhere else. | high |
| `.github/workflows/verification_automerge_risk.yml:37:3` | medium | **A-039** [01N-46 · 02N-39] Job ids do not follow the file role: `risk` (file `automerge_risk`) and `review` (file `reviewer`). Users see `verify / automerge_risk / risk` and `verify / review (code) / review`. | Rename the job to `automerge_risk` (and `review` to `reviewer` if desired), then update README.md:82 and setup_playground.sh:21. Renaming changes required-check names. | medium |
| `.github/workflows/verification_automerge_risk.yml:74:1` | medium *(rated medium/low)* | **A-040** [02S-12 · 01S-12 · 01C-30] Comments with `factory-review:` markers are accepted from any author, and `map(last)` picks the newest. Any commenter can replace a reviewer's text in the risk model's context. | Filter by `.author.login` equal to the factory bot or app login. | high |
| `.github/workflows/verification_automerge_risk.yml:95:24` | medium | **A-041** [02N-05 · 01N-05] The auto-merge reviewer has 5 names: file `automerge_risk`, job `risk`, assignment `risk_analysis`, prompt `review_automerge_risk`, summary `AUTO-MERGE`. | Pick one stem (`automerge_risk`). Keep `risk_analysis` only if a second risk lens is planned. | low |
| `.github/workflows/verification_oracle.yml:134:11` | medium *(rated medium/low)* | **A-042** [01C-15 · 01N-37 · 01S-23] Bypass labels from all enabled oracles are merged into one set, so any one label bypasses every oracle. The audit message lists every label, not the one that was used. | Apply each oracle's own `bypass_label` only to that oracle's findings. | high |
| `.github/workflows/verification_oracle.yml:197:39` | medium | **A-043** [02N-08 · 01N-06] The decision to post a comment greps for the prose "protected change" from line 143. Rewording that message silently stops the comments. | Have the Python write a flag file or step output (`has_findings`) and test that instead. | high |
| `.github/workflows/verification_oracle.yml:68:1` | medium *(rated medium/low)* | **A-044** [02C-15 · 01C-14 · 01S-11 · 02S-26] `gh pr diff --name-only` lists only the new path of a rename, so moving a protected file out of its directory goes unseen. Very large PRs make the diff API fail, and the job errors with no label. | Use `gh api repos/{r}/pulls/{n}/files --paginate` and include `previous_filename`. Fall back to the files API for large diffs. | medium |
| `.github/workflows/verification_oracle.yml:84:15` | medium *(rated medium/low)* | **A-045** [01C-16 · 02C-34] A config typo (`oracle:` instead of `oracles:`, every oracle disabled, `enabled: "false"`) silently yields GREEN. This contradicts README:40, which says a missing config fails. A non-dict value crashes the script, then C-04 applies. | Fail when no oracle has `enabled: true`, and check the types of `enabled` and `paths`. | high |
| `.github/workflows/verification_oracle.yml:86:1` | medium | **A-046** [02C-14 · 01C-13] The CODEOWNERS matcher differs from GitHub's. A bare `docs` never matches `docs/x`. `logs/` is anchored to the root only. `fnmatch` `*` crosses `/`, so `docs/*` matches nested files. Root paths miss `**/x`. Inline `# comments` become owners. | Use a gitignore-style matcher (for example the `pathspec` library with `gitwildmatch`), and strip trailing `#` comments. | medium |
| `.github/workflows/verification_reviewer.yml:82:13` | medium *(rated medium/low)* | **A-047** [01C-18 · 01S-27] The verdict grep is not anchored. `FACTORY-VERDICT: GREENISH` and `not FACTORY-VERDICT: GREEN` both pass. Two matches on one line write a bare `RED` line into `GITHUB_OUTPUT`. The same code is in `verification_automerge_risk.yml:115`. | `tail -n 1 \| tr -d '\r' \| grep -xE 'FACTORY-VERDICT: (GREEN\|RED)'`. | high |
| `.github/workflows/verification_reviewer.yml:87:1` | medium *(rated medium/low/info)* | **A-048** [02C-31 · 01N-24 · 01C-41 · 01S-25 · 02N-07 · 02S-18] `${{ inputs.reviewer }}` is pasted straight into `run:` scripts (lines 87, 96, 98). That is the script-injection pattern. The value is safe today but is an unchecked input. | Pass the value through `env: REVIEWER: ...` and use `$REVIEWER`. | high |
| `README.md:117:1` | medium | **A-049** [02S-15] README invites custom review agents to fetch the PR tree. Building, testing or running tools on that tree inside a process that holds `GH_TOKEN` and `MODEL_API_KEY` leaks both. | Document that PR code must run in a separate step or container with no secrets in its env. | medium |
| `README.md:56:1` | medium | **A-050** [01C-34] "any changed file that an owner claims must be approved": the oracle never checks approvals, and verification does not run again on reviews. Only the bypass label clears it. | Fix the wording, or check owner approvals via the PR reviews API and trigger on `pull_request_review`. | medium |
| `README.md:65:5` | medium *(rated medium/low)* | **A-051** [02N-49 · 01N-44] The README calls `gate` a workflow here and at :13. It is a job in `verification.yml`. Line 7 says "the `orchestrate` workflow in the consuming repo", but the consumer file is `factory_build.yml`. | Say "the `gate` job" and "the `factory_build.yml` workflow, which calls `orchestrate`". | high |
| `README.md:76:1` | medium *(rated medium/low)* | **A-052** [01C-22 · 01N-48 · 02N-53] The setup steps never create the stage labels. `gh issue edit --add-label triaged` fails on a missing label after the report is posted. `orchestrate_build.yml:56` hides that with `\|\| true`, leaving `planned`. A later retry that re-adds `planned` then fires no event. | Document the label list, or run `gh label create <l> \|\| true` before each move. Drop the `\|\| true` at line 56. | high |
| `templates/factory_build.yml:1:7` | medium | **A-053** [02N-38 · 01N-45] The file is `factory_build.yml` and its run name is "Factory build". It routes triage and plan too, so the Actions list shows "Factory build" for triage runs. | Rename to `factory_issue.yml` / "Factory issue pipeline". Update the README and `setup_playground.sh`. | medium |
| `templates/factory_verification.yml:4:1` | medium *(rated medium/info)* | **A-054** [02S-14 · 01S-33] No guard or warning about fork PRs. A consumer who switches to `pull_request_target` to make forks work turns S-01 into secret theft by any outsider. | Add `if: github.event.pull_request.head.repo.full_name == github.repository` and a comment that forbids `pull_request_target`. | high |
| `templates/factory_verification.yml:5:5` | medium *(rated medium/low)* | **A-055** [01C-33 · 01N-70 · 02C-37] The trigger list has no `unlabeled`, so removing `oracle-bypass` leaves a stale GREEN oracle check. There is no `reopened`. PRs from forks and Dependabot get no secrets, so every check fails; this is not documented. | Add `unlabeled` (filtered on the bypass label) and `reopened`. Document that fork PRs are unsupported. | medium |
| `test/run_scenario.sh:86:5` | medium | **A-056** [01C-37] The `red` scenario opens its PR from `scenario/red-*`. On retry the stub builds on `stub/issue-N`, finds no PR there, and opens a second PR, so retries restart from zero. The scenario does not test "2 retries -> blocked". C-01 also stalls it. | Open the scenario PR from `stub/issue-$n` so the stub reuses it. | medium |
| `.github/actions/agent/action.yml:107:1` | low | **A-057** [02C-33] Agent stdout is held in memory until the agent exits. A long build shows nothing live, and a timeout kill loses all of it. | Stream line by line to both the console and `agent-stdout.log` (`Popen` with a read loop, or `tee`). | high |
| `.github/actions/agent/action.yml:108:9` | low | **A-058** [01S-26 · 02S-21] Agent stdout is replayed into the log unescaped. Text echoed from issues or diffs can issue workflow commands, and on public repos the log is public. | Wrap with `::stop-commands::<random>` before and after; keep stdout out of the log or summarize it. | medium |
| `.github/actions/agent/action.yml:12:3` | low | **A-059** [01N-33 · 02N-21] `issue_number`, `pr_number`, and `model` have no `description`, unlike the other action inputs. The same holds for `model` and `model_api_base` in every partial. | Add one-line descriptions. | high |
| `.github/actions/agent/action.yml:79:1` | low | **A-060** [02S-19 · 01C-26 · 02C-32] `echo "AGENT_COMMAND=$COMMAND" >> $GITHUB_ENV` has no delimiter. The jq check allows multi-line JSON, so a crafted value can inject extra env lines. | Write `jq -c .` output with a heredoc delimiter, or pass the command as a step env var. | high |
| `.github/actions/agent/action.yml:79:9` | low | **A-061** [02N-12 · 01N-18] `AGENT_COMMAND` goes to `$GITHUB_ENV`. It lacks the `FACTORY_` prefix (C9). It also leaks into the agent's env and into the caller job's later steps. | Use a step output, or name it `FACTORY_AGENT_COMMAND`. | medium |
| `.github/actions/agent/action.yml:94:9` | low | **A-062** [01S-28 · 02S-32 · 01C-27] Context files use fixed `/tmp` paths. On a self-hosted runner a stale file from another run or repo is read when the current run has no issue or PR. | Use `$RUNNER_TEMP` and delete files at start and end. | high |
| `.github/actions/agent/action.yml:97:9` | low | **A-063** [01N-19] `FACTORY_OUTPUT` holds the report path, while the action output is `report_path` and the file is `factory-report.md`. Helpers vary too: `write_report`, `write_output`, `write`. | Long term, name it `FACTORY_REPORT`; short term align helper names on `write_report`. | low |
| `.github/actions/agent/harness.py:122:1` | low *(rated low/info)* | **A-064** [02N-14 · 01N-22] Handlers are `do_<assignment>` here but plain `<assignment>` in `agent_skeleton.py:50` and the playground `agent.py:42`. The writer is `write_report`, `write_output` (`agent_skeleton.py:45`), and `write` (`agent.py:25`). | Use the same handler and writer names in all three files. | high |
| `.github/actions/agent/harness.py:140:9` | low | **A-065** [02N-29 · 01N-12 · 01S-29 · 02S-24] The default agent is told it "may use `gh` commands". It is a plain chat call with no tools. The reviewer prompts also say "working tree = PR head", but the action checks out the default branch (`action.yml:50`). | Drop the `gh` sentence. Reword prompts to "the diff below". | medium |
| `.github/actions/agent/harness.py:148:1` | low | **A-066** [02C-28 · 02N-28] The strict-RED scan reads every `- ...: RED` line in the context, including review comment bodies. A bullet like "- Severity: RED" in a GREEN review forces RED. The playground stub and the skeleton use a broader `": RED"` test. | Scan only the `## Verdicts` section, or pass verdicts in a separate file. | high |
| `.github/actions/agent/harness.py:26:1` | low | **A-067** [01N-21] `API_BASE` and `API_KEY` drop the `MODEL_` prefix that `MODEL` and the env vars carry. | Rename to `MODEL_API_BASE` and `MODEL_API_KEY`. | high |
| `.github/actions/agent/harness.py:32:1` | low | **A-068** [02N-13 · 01N-20] The constant `HOME` holds `FACTORY_HOME` (the action directory). The name reads like the user's `$HOME`. | Rename to `ACTION_DIR`, or name the env var `FACTORY_ACTION_PATH`. | high |
| `.github/actions/agent/harness.py:66:1` | low | **A-069** [02C-29 · 01C-29] Only `HTTPError` is caught. A timeout, `URLError`, a missing `choices`, or `content: null` gives a traceback or a `TypeError`. The diff is sent with no size limit, so large PRs exceed the model's context. | Catch broad exceptions in `call_model` and route them to `fail()`. Truncate the diff and say so in the prompt. | high |
| `.github/actions/agent/harness.py:69:1` | low | **A-070** [02S-22] The model API error body (500 chars) goes to the log. Some providers echo request fragments or account details there. | Log the status code and a redacted body. | high |
| `.github/workflows/orchestrate.yml:11:22` | low *(rated low/info)* | **A-071** [02N-22 · 01N-63 · 02C-45] The `stage` description lists `building`. No job handles that value, and `templates/factory_build.yml:14` filters it out. | List `new \| triaged \| planned`. | high |
| `.github/workflows/orchestrate.yml:29:9` | low | **A-072** [02C-39] `FACTORY_TOKEN` is `required: true` everywhere, while README:19 says App secrets can replace it. `MODEL_API_KEY` is required only in `verification.yml:66`, though stub agents need no key. | Make both `required: false`. The steps already fall back. | high |
| `.github/workflows/orchestrate.yml:42:1` | low *(rated low/info)* | **A-073** [02C-48 · 01C-44] A concurrency group keeps one running and one pending run. A third label event for the same issue cancels the pending one. Gate label edits are outside this group. | Accept and document this, or include the stage in the group key. | medium |
| `.github/workflows/orchestrate_build.yml:102:11` | low | **A-074** [02N-47] User text mixes "PR" and "pull request". "PR" appears here, in the gate comments, and at `README.md:19,82,117`. The oracle comments and most of the README say "pull request". | Say "pull request" in user text, or define "PR" once in the README. | high |
| `.github/workflows/orchestrate_build.yml:102:59` | low | **A-075** [01N-57] "build agent opened PR #N" is posted on every gate retry, even when the agent reused the existing PR. | Say "build agent updated PR #N" or "PR #N ready". | high |
| `.github/workflows/orchestrate_build.yml:55:11` | low | **A-076** [02N-16 · 01N-13] Step env uses `ISSUE` and `PR` for numbers. The agent contract uses `ISSUE_NUMBER` and `PR_NUMBER` for the same values. Many steps follow this pattern. | Use `ISSUE_NUMBER` and `PR_NUMBER` in step env too. | high |
| `.github/workflows/orchestrate_build.yml:75:1` | low | **A-077** [02C-23] With `pipefail`, a `grep` with no match fails the assignment and exits the step before the `::error::` message prints. | Append `\|\| true` inside the substitution: `n=$(grep ... \| tail -n1 \| cut -d= -f2 \|\| true)`. | high |
| `.github/workflows/orchestrate_build.yml:93:7` | low | **A-078** [02N-23 · 01N-40] The comment names `factory_gate`. No such workflow exists; the gate is the `gate` job in `verification.yml`. | Write "the `gate` job in verification.yml". | high |
| `.github/workflows/orchestrate_build.yml:95:9` | low | **A-079** [02N-31 · 01N-38] `Report PR` calls `gh` without `GH_REPO`. `Enter building` in the same job sets it. Other steps also omit it: the triage and plan post steps, both `Post review comment` steps, and the oracle steps. These work only because a checkout ran earlier. | Set `GH_REPO` on every step that calls `gh`. | high |
| `.github/workflows/orchestrate_triage.yml:41:9` | low | **A-080** [02N-56 · 01N-54] Unnamed steps show in the Actions log as "Run actions/create-github-app-token@v1", and so on. This covers every `app-token` step (7), every `agent` step (5), upload/download-artifact, and the `matrix` and `aggregate` steps. | Add names such as `Mint app token` and `Run agent`. | high |
| `.github/workflows/orchestrate_triage.yml:56:11` | low | **A-081** [02N-10 · 01N-28] The default URL `https://api.mistral.ai/v1` is hard-coded 7 times. It appears in 5 partials, `action.yml:24`, and `harness.py:26`. | Keep the default only in `action.yml`. Pass `inputs.model_api_base` through as-is. | medium |
| `.github/workflows/orchestrate_triage.yml:68:11` | low | **A-082** [02N-43 · 01N-56] Triage and plan (`orchestrate_plan.yml:68`) post the raw report with no `🏭` heading or hidden marker. Build and gate comments are one-line `🏭` messages. That makes three comment styles. | Add a heading, such as `## 🏭 Factory triage`, and a `<!-- factory-triage -->` marker. | high |
| `.github/workflows/verification.yml:118:1` | low | **A-083** [02C-30] A consumer passing `model_map: ''` makes `fromJSON('')` fail the whole workflow. | Use `fromJSON(inputs.model_map \|\| '{}')`. | high |
| `.github/workflows/verification.yml:132:5` | low | **A-084** [01C-31] `always()` runs `automerge_risk` and `verdict` even after the run is cancelled. | Use `!cancelled()`. | high |
| `.github/workflows/verification.yml:184:11` | low | **A-085** [02N-57 · 01N-61 · 01N-62] Most `::error::` messages start lowercase (C19). This one and `harness.py:170` start with a capital. `harness.py:80` says "prompt asset" but :88 says "reviewer instructions" for the same kind of file. | Use lowercase starts and one term ("prompt file"). | high |
| `.github/workflows/verification.yml:219:1` | low | **A-086** [02C-25] Human PRs with no `#n`, or with an empty (null) body, make the gate exit 1. That puts a red X on every non-factory PR, and `\|\| true` hides auth errors as "no reference". | Exit 0 with a notice when no linked issue is found. Use `(.body // "")`. | high |
| `.github/workflows/verification.yml:223:11` | low | **A-087** [02N-17 · 01N-16] Step `issue` outputs `number`, while step `pr` outputs `pr_number` (`orchestrate_build.yml:80`). Step `checks` outputs `red=true/false` (:236), not a `verdict=GREEN/RED` like other steps. | Use `issue_number`. Use `verdict=GREEN/RED` or `passed=true/false`. | medium |
| `.github/workflows/verification.yml:239:1` | low | **A-088** [02C-24] Any `gh pr checks` error (network, rate limit, bad token) counts as red, which uses up a retry and a build run. | Branch on exit code: 1 means red, 8 means pending. Anything else fails the gate job without moving labels. | medium |
| `.github/workflows/verification.yml:243:15` | low | **A-089** [02N-55 · 01N-53 · 01N-51 · 01N-52] Step names break C5. `Done` is not a verb phrase. `RED fails the job` (`verification_reviewer.yml:109`), `RED fails the check` (`verification_oracle.yml:213`), and `RED fails the check (auto-merge holds)` (`verification_automerge_risk.yml:142`) say one thing three ways. The same goes for `Extract verdict` vs `Extract verdict (deterministic)`. | Use `Mark issue done`, and use one wording for each repeated step. | high |
| `.github/workflows/verification.yml:251:11` | low *(rated low/info)* | **A-090** [02N-44 · 01N-76] Gate comments use arrow chains like "issue #N → done" (also lines 269 and 277). `AGENTS.md:8` bans arrow chains. | Write "Issue #N moved to `done`." | high |
| `.github/workflows/verification.yml:269:13` | low | **A-091** [02N-46] The gate's oracle comment says "or change the plan". The oracle's own comment says "or change the pull request" (`verification_oracle.yml:157-158`). | Use the same advice in both. | high |
| `.github/workflows/verification.yml:269:142` | low | **A-092** [01N-58] "Add the bypass label" does not name the label, so users must look it up. | Name it (default `oracle-bypass`) or point to the oracle comment that lists it. | high |
| `.github/workflows/verification.yml:276:25` | low | **A-093** [01N-27] The retry limit `-ge 2` and the text "3 red gate runs" (:277) are separate magic numbers that can drift. | Define `MAX_RETRIES=2` and derive both. | high |
| `.github/workflows/verification.yml:278:1` | low | **A-094** [02C-26 · 01C-43 · 01N-26] `--remove-label building` lacks `\|\| true` here, unlike lines 252, 270, and 285. If the label is gone, the step aborts before adding `blocked`. | Add `\|\| true`, or remove and add in a single `gh issue edit`. | high |
| `.github/workflows/verification.yml:77:1` | low | **A-095** [02S-29 · 01S-24] GITHUB_TOKEN gets `issues: write` and `pull-requests: write` (and `contents: write` in `orchestrate.yml:39`), but the FACTORY token does those writes. | Set minimal job-level permissions. Use `contents: read` where nothing pushes with GITHUB_TOKEN. | medium |
| `.github/workflows/verification.yml:83:3` | low *(rated low/info)* | **A-096** [02N-30 · 01N-39] Jobs `matrix` and `verdict` (:158) have no `timeout-minutes`. Every other factory job sets one (C20). | Add `timeout-minutes: 5`. | high |
| `.github/workflows/verification.yml:89:7` | low *(rated low/info)* | **A-097** [01N-15 · 02N-32] Step id `build` in the `matrix` job reuses the name of the build stage and assignment. | Rename to `reviewers` (the output it produces). | high |
| `.github/workflows/verification.yml:91:11` | low *(rated low/info)* | **A-098** [01N-14 · 02N-37] Matrix toggles are passed as bare `SECURITY`, `ADVERSARIAL`, `CODE`, `COMMENTS`, `DOCS`. `CODE` is a generic name that other tools also read. | Use `RUN_SECURITY` etc., matching the input names. | high |
| `.github/workflows/verification_automerge_risk.yml:1:7` | low | **A-099** [02N-48] The display name says "automerge". Prose everywhere else says "auto-merge" ("Enable auto-merge" step, `review_automerge_risk.md:1`, README). | Use the name "Verification auto-merge risk". | high |
| `.github/workflows/verification_automerge_risk.yml:77:56` | low | **A-100** [01N-25] The marker regex `[a-z_-]+` silently drops reviewers whose names contain digits or capitals. No doc states that constraint. | Document "reviewer names are `[a-z_-]+`" in README.md:128, or widen the regex. | medium |
| `.github/workflows/verification_automerge_risk.yml:90:15` | low | **A-101** [01N-23 · 02N-11] Temp files mix `/tmp/factory-*` (seam) with unprefixed names (`/tmp/verdicts.md`, `/tmp/risk-context.md`, `/tmp/oracle-*.txt`, `/tmp/changed-files.txt`, `/tmp/pr-labels.txt`). | Use the `/tmp/factory-` prefix for all. | high |
| `.github/workflows/verification_oracle.yml:138:1` | low | **A-102** [02C-36] The bypass label stays on the PR, so later pushes that add new protected changes pass with no fresh human decision. | Remove the bypass label on `synchronize`, or tie the bypass to a head SHA. | medium |
| `.github/workflows/verification_oracle.yml:150:23` | low | **A-103** [02N-54 · 01N-59 · 01N-60] "Bypassed with label `a`, `b`" lists every configured bypass label, even unused ones, under a singular "label". "No oracles are enabled" (:164) fires only when the `oracles` key is empty, not when all oracles are disabled. | List only the applied labels. Check `enabled` before printing the "none enabled" line. | high |
| `.github/workflows/verification_oracle.yml:189:1` | low | **A-104** [02C-35] If the oracle errors before "Act on verdict" (bad config, diff API failure), an earlier `oracle-failed` label stays. The gate then blocks on stale data. | Remove `oracle-failed` at job start, or have the gate read the current oracle result (see C-13). | medium |
| `.github/workflows/verification_oracle.yml:199:13` | low | **A-105** [02N-42 · 01N-55] The oracle heading is `## 🏭 Oracle`, not `## 🏭 Factory review — ...` (C14). Its marker is `factory-review:oracle` (:201), though it is not a review. The collector then labels it "factory review: oracle" (`verification_automerge_risk.yml:84`). | Use `## 🏭 Factory oracle` and the marker `factory-oracle`, or document that oracle counts as a review. | medium |
| `.github/workflows/verification_oracle.yml:31:7` | low | **A-106** [01N-17 · 02N-19] The oracle job declares output `verdict`, but the workflow has no `workflow_call.outputs`, so it is dead. The reviewer partial exposes it; the risk partial exposes nothing. | Expose `verdict` from all three partials, or from none. | high |
| `.github/workflows/verification_oracle.yml:61:9` | low | **A-107** [01C-45] The `pip install` fallback fails under PEP 668 (Python's "externally managed environment" rule) on Ubuntu 24.04 if PyYAML is ever missing. `fetch-depth: 0` (line 45) fetches the full history for nothing. | Use `pip install --user --break-system-packages pyyaml`, and drop `fetch-depth`. | medium |
| `.github/workflows/verification_oracle.yml:80:11` | low | **A-108** [02N-27] The embedded Python uses one-letter or short names (`l`, `o`, `co`, `pp`, `cand`, `own`) and `%` formatting. The harness uses descriptive names and f-strings (C17). `REPO` here is a path; in the shell scripts `REPO` is `owner/repo`. | Use descriptive names and f-strings. Rename `REPO` to `WORKSPACE`. | high |
| `.github/workflows/verification_reviewer.yml:104:1` | low *(rated low/info)* | **A-109** [02C-47 · 01C-32] On "re-run failed jobs", `upload-artifact@v4` can clash with the earlier attempt's artifact of the same name. The roll-up can also read a stale verdict. | Verify re-run behavior. Set `overwrite: true` on the uploads. | low |
| `.github/workflows/verification_reviewer.yml:87:17` | low | **A-110** [01N-50 · 02N-41] Step-summary verdict lines use four formats: `FACTORY-REVIEW <name>: v`, `FACTORY-ORACLE: v` (oracle:178), `AUTO-MERGE: SAFE\|UNSAFE` (risk:120), `## 🏭 Factory verification: **v**`. | Use one format, for example `FACTORY-VERDICT <name>: GREEN\|RED`. | high |
| `README.md:124:1` | low *(rated low/info)* | **A-111** [02N-50 · 01C-36 · 02C-44 · 01N-64] The `.github/actions/agent/` bullet appears twice (lines 124 and 125). Line 128 says adding a reviewer "takes two steps", but `verification.yml:91-103` also needs an env line and an `add` call. | Delete line 124. List all edits needed for a new reviewer. | high |
| `README.md:76:9` | low | **A-112** [01N-65] "Copy the two files from `templates/`", but that directory has three files. | Name the two workflow files explicitly. | high |
| `README.md:7:1` | low | **A-113** [02N-52 · 01N-49] Stage labels (`new`, `done`, `blocked`, ...) have no namespace, but oracle labels do (`oracle-`). Generic names likely collide with labels the consumer repo already uses. | Prefix them, e.g. `factory:new`. This is a large rename. | low |
| `README.md:7:1` | low | **A-114** [01C-35] "each move re-runs the orchestrate workflow": moves to `building`, `done` and `blocked` are filtered out by the template's `if`. | Say that only `new`, `triaged` and `planned` start a stage. | high |
| `README.md:90:1` | low *(rated low/info)* | **A-115** [02N-51 · 01N-66 · 01C-46] The env table omits `FACTORY_HOME`, which the action sets (`action.yml:93`). The skeleton contract (`templates/agent_skeleton.py:9`) omits `FACTORY_HOME` and `MODEL_API_BASE`. | Add both to the table and the docstring. | high |
| `templates/agent_skeleton.py:51:5` | low *(rated low/info)* | **A-116** [01N-71 · 02N-36] Users copy this file. `issue` is assigned and never used, and `open()` is never closed. | Use `issue = json.loads(read(ISSUE_JSON))` and reference it in the stub message. | high |
| `templates/factory_verification.yml:17:73` | low *(rated low/info)* | **A-117** [01N-69 · 02C-49] The bypass label name is hard-coded in four places: template filter, oracle default (oracle:137), README, setup script. Changing one breaks the re-run on bypass. | Keep the template comment, and add a README warning next to the `bypass_label` example. | medium |
| `test/playground/.github/factory/agent.py:16:1` | low | **A-118** [02N-15 · 01N-32] The constants are `ISSUE` and `PR`. C17 would give `ISSUE_NUMBER` and `PR_NUMBER`. Line 94 reads `FACTORY_CONTEXT` inline instead of using a `CONTEXT` constant. | Rename the constants. Add `CONTEXT` and the `read()` helper. | high |
| `test/run_scenario.sh:64:1` | low *(rated low/info)* | **A-119** [02C-41 · 01C-38 · 01N-31] `open_pr` returns the PR URL, not the number, so PASS lines read "PR #https://...". The `RETURN` trap set in the function stays set after the function returns. | Use `echo "${url##*/}"`, and `trap - RETURN` after cleanup. | high |
| `test/setup_playground.sh:108:1` | low | **A-120** [02S-30 · 01S-30] `gh secret set ... --body "$MODEL_API_KEY"` puts the key on the command line, where other local processes can see it in `ps`. | Pipe it: `printf %s "$MODEL_API_KEY" \| gh secret set MODEL_API_KEY`. | high |
| `test/setup_playground.sh:112:1` | low | **A-121** [02C-42 · 01C-39 · 01N-67] The message says "required checks: ci, oracle", but the list requires all 10 checks. Turning off any reviewer then blocks every merge. | Make the message match the list, or derive the list from the toggles. | high |
| `test/setup_playground.sh:112:6` | low | **A-122** [02N-58 · 01N-68] The log says "required checks: ci, oracle", but line 21 sets 10 checks. Line 24 prints an error to stdout without `!!`. Line 88 prints "nothing to commit" without `==>` (C18). | Fix the log text and use the `==>` and `!!` prefixes consistently. | high |
| `test/setup_playground.sh:119:1` | low | **A-123** [02S-31 · 01S-31] Playground protection sets `allow_force_pushes: true` and `enforce_admins: false` (`:116`). Any push-capable token, including the agent's, can skip the gate. | Set `false` and `true`. The bench should mirror a safe consumer setup. | high |
| `test/setup_playground.sh:12:5` | low | **A-124** [01N-29] Env var `FACTORY_APP_PRIVATE_KEY` holds a file path here, but the secret with the same name holds the key itself. | Rename the env var to `FACTORY_APP_PRIVATE_KEY_FILE`. | high |
| `test/setup_playground.sh:21:1` | low *(rated low/info)* | **A-125** [02N-26 · 01C-40 · 01N-30] `REQUIRED_CHECKS=(...)` is a one-element bash array that lines 115 and 125 use as a scalar. `LABELS` (:18) is a real array. | Assign a plain string: `REQUIRED_CHECKS='[...]'`. | high |
| `test/setup_playground.sh:40:1` | low | **A-126** [02C-43] The header says a re-run "resets the bench content", but only `.github/workflows` is wiped. A merged `FAIL` or `stub-*.txt` survives and turns `ci` red for every later scenario. | Remove known scenario files (`FAIL`, `stub-*.txt`, `protected/`) during reseed. | high |
| `.github/actions/agent/action.yml:1:7` | info | **A-127** [01N-41] The action `name` is quoted (`'Factory agent'`); all workflow names are unquoted. | Drop the quotes. | high |
| `.github/actions/agent/action.yml:94:9` | info | **A-128** [02N-34] The literal `/tmp/factory-issue.json` (and `factory-pr.diff`) is written at :60/:63 and set again in env at :94/:95. | Set the paths once in env and reuse them in `Prepare context`. | high |
| `.github/actions/agent/prompts/issue_triage.md:11:3` | info | **A-129** [02N-59] The marker `OUT-OF-SCOPE` lacks the `FACTORY-` prefix that `FACTORY-VERDICT` uses. It is the first line of a public issue comment. | Keep it for compatibility, or move to `FACTORY-TRIAGE: OUT-OF-SCOPE` in a breaking release. | low |
| `.github/actions/agent/prompts/issue_triage.md:1:1` | info | **A-130** [02N-35 · 01N-36] The issue prompts lack the `# <Name>` heading and `## Output contract` section that all reviewer prompts have (C16). Only `review_code.md:16` and `review_security.md:17` add the "blocking findings first" rule. | Add the heading and contract section. Apply the ordering rule to all reviewers or none. | medium |
| `.github/workflows/orchestrate_build.yml:73:11` | info | **A-131** [02N-18] The env name `STDOUT_LOG` holds the `stdout_path` output, and `REPORT` holds `report_path`. The env name does not match the output name. | Use `STDOUT_PATH` and `REPORT_PATH`. | high |
| `.github/workflows/verification.yml:10:22` | info | **A-132** [02N-20 · 01N-34] Input descriptions use double quotes at lines 10, 15, 53, 58, 73 and `verification_oracle.yml:10`. Everywhere else, including `verification.yml:48`, uses single quotes. | Use single quotes throughout. | high |
| `.github/workflows/verification.yml:178:13` | info | **A-133** [02N-25] The shell variable `n` means a reviewer name here and in `verification_automerge_risk.yml:67`. It means an issue number at :218 and a PR number in `orchestrate_build.yml:75`. | Use `name`, `issue`, and `pr`. | high |
| `.github/workflows/verification.yml:200:1` | info | **A-134** [02S-34] The gate mints its app token at job start, then watches checks for up to 60 minutes. Later steps can run with an expired token, while a PAT fallback never expires. | Mint a second token after the watch step. Prefer expiring credentials. | medium |
| `.github/workflows/verification.yml:43:7` | info | **A-135** [01N-35] `model_api_base` and `agent_command` sit between the `run_*` toggles. Other workflows list `model_api_base` right after `model`. | Group model inputs, then toggles, then oracle inputs. | high |
| `.github/workflows/verification_automerge_risk.yml:51:9` | info | **A-136** [02N-33] Step key order varies. `continue-on-error` comes before `uses` here but after it at `verification.yml:166`. The `app-token` steps order keys id/if/env/uses/with; the `agent` steps order them id/uses/with/env. | Use one order: name, id, if, uses, with, env, run. | high |
| `README.md:13:1` | info | **A-137** [02C-46] Says `blocked` is set "by the gate workflow", but triage also sets `blocked` for out-of-scope issues (line 10). | Say "set by triage (out of scope) or the gate". | high |
| `README.md:3:1` | info | **A-138** [02N-61 · 01N-77] The repo, the playground, and the git identities say "autoshop". Every workflow, label comment, env var, and doc term says "factory". New users see two product names. | Add one README sentence: "autoshop is the repo; 'the factory' is what it runs." | high |
| `README.md:9:1` | info | **A-139** [01N-72] Label forms are mixed: `new` (adjective), `triaged`/`planned`/`done`/`blocked` (state), `building` (in progress). | Accept as-is, or rename `building` to `in-build` if labels are ever renamed. | low |
| `templates/factory_build.yml:14:5` | info | **A-140** [01S-34] Anyone with triage rights can add `triaged` or `planned` directly and skip earlier stages. | Document it, or check the issue's label history before running a stage. | medium |
| `templates/factory_build.yml:4:1` | info | **A-141** [02S-33] Issue forms can auto-apply the `new` label, which would let any outsider start the pipeline. README:9 assumes a human adds it. | Document it. Optionally check that `github.event.sender` has triage permission. | medium |
| `test/playground/.github/factory/agent.py:5:28` | info | **A-142** [01N-74] Marker `[wontfix]` has no `stub-` prefix, unlike `[stub-red]`. | Rename to `[stub-wontfix]` and update playground README. | high |
| `test/playground/.github/workflows/ci.yml:14:15` | info | **A-143** [02N-60 · 01N-75] The playground `ci.yml` uses lowercase `name: ci` and step `smoke`, against C2 and C5. The workflow name is deliberate (it is a required check name), but the step name is not. | Rename the step to `Smoke test`. Keep `ci`. | high |
| `test/run_scenario.sh:15:8` | info | **A-144** [01N-73] Usage text says `run_scenario.sh`; the header (:5) and setup output (setup_playground.sh:130) say `test/run_scenario.sh`. | Use `test/run_scenario.sh` in all three. | high |

## Verification

Every row was checked against the code at commit `ffd115e`. The verdicts mean:

- **Confirmed:** the code shows the defect as described.
- **Plausible:** the code supports it, but the outcome depends on GitHub or `gh` runtime behavior. That needs a real workflow run to prove.
- **Partly false:** the defect exists but is overstated; the note says what holds.
- **Debatable:** a style or naming preference, not a defect.
- **Likely false positive:** does not hold up against the code.

| verdict | rows |
| --- | --- |
| Confirmed | 128 |
| Plausible | 8 |
| Partly false | 2 |
| Debatable | 5 |
| Likely false positive | 1 |

| ID | verdict | note |
| --- | --- | --- |
| A-001 | Confirmed | Composite checkout uses the default token with `persist-credentials` on; the stub's `git push` (`agent.py:68`) uses it. GitHub starts no runs for `GITHUB_TOKEN` pushes. |
| A-002 | Confirmed | `action.yml:60` fetches every comment; the build agent gets `GH_TOKEN`; `orchestrate_build.yml:91` enables auto-merge. Impact depends on how much the consumer's build agent trusts issue text. |
| A-003 | Confirmed | `verification.yml:175-176` skips missing files; neither `verdict` nor `automerge_risk` checks `needs.*.result`. |
| A-004 | Confirmed | `pull_request` runs the PR's copy of the workflow. `agent_command`, `run_oracle` and `oracle_config` all come from that copy, so README:57 and README:117 overclaim. |
| A-005 | Confirmed | `subprocess.run(cmd, env=os.environ)` at `action.yml:107`. |
| A-006 | Confirmed | `GH_TOKEN` is set for every assignment (`action.yml:91`); job `permissions:` do not limit a PAT or app token. |
| A-007 | Confirmed | Prompts name `/tmp/pr.diff`, `review.md` and "working tree = PR head"; none hold for the default harness. Severity high is generous; medium fits better. |
| A-008 | Confirmed | Five `uses: primalivet/autoshop/.github/actions/agent@main` lines. |
| A-009 | Confirmed | `needs: review` only (`verification.yml:131`). |
| A-010 | Confirmed | `capture("#(?<n>[0-9]+)")` takes the first match; the gate runs on every PR. |
| A-011 | Plausible | Code confirms the gate has no `needs` and treats "no required checks" as green. That `gh pr checks --required` hides not-yet-created checks is gh runtime behavior, not proven here. |
| A-012 | Confirmed | Only label presence is checked (`verification_oracle.yml:138`); events from an app token do trigger the re-run. |
| A-013 | Confirmed | Artifact holds `oracle-verdict.txt`; both readers glob `verdict.txt`. |
| A-014 | Confirmed | CODEOWNERS is read from the `refs/pull/N/head` checkout. |
| A-015 | Confirmed | File does not exist. Severity high (from one report) is overstated; it is a wrong path in an error message, low. |
| A-016 | Confirmed | `python3 -c` and `python3 -` put the working directory (the PR checkout) first on `sys.path`; `yaml` and `fnmatch` are not frozen, so they can be shadowed. |
| A-017 | Confirmed | A missing report makes `cat ""` fail, so the upload step is skipped. |
| A-018 | Confirmed | README:34 says "oracle included", which is false (A-013, A-009). README:82 partly mitigates by advising to require the oracle check. |
| A-019 | Confirmed | README:78 asks for `repo` + `workflow` scopes. |
| A-020 | Confirmed |  |
| A-021 | Confirmed |  |
| A-022 | Confirmed |  |
| A-023 | Plausible | The GitHub diff API rejects very large diffs; the exact limit is not proven here. |
| A-024 | Confirmed |  |
| A-025 | Confirmed |  |
| A-026 | Plausible | Whether a step's own `env:` is visible in its `if:` needs a test run. If it is not, the app token is never minted and every job silently falls back to `FACTORY_TOKEN`. |
| A-027 | Confirmed |  |
| A-028 | Confirmed |  |
| A-029 | Confirmed |  |
| A-030 | Confirmed | `--merge` with `|| true` is confirmed. The second claim (auto-merge merging at once with no required checks) depends on gh behavior and is plausible. |
| A-031 | Confirmed |  |
| A-032 | Confirmed |  |
| A-033 | Confirmed |  |
| A-034 | Plausible | Depends on queue time; timeouts leave the issue on `building` (confirmed: no failure handling). |
| A-035 | Confirmed |  |
| A-036 | Confirmed |  |
| A-037 | Confirmed |  |
| A-038 | Confirmed |  |
| A-039 | Confirmed |  |
| A-040 | Confirmed |  |
| A-041 | Confirmed |  |
| A-042 | Confirmed |  |
| A-043 | Confirmed |  |
| A-044 | Plausible | Rename handling depends on how `gh pr diff --name-only` parses the patch; the files API with `previous_filename` is the safe fix either way. |
| A-045 | Confirmed |  |
| A-046 | Confirmed |  |
| A-047 | Confirmed |  |
| A-048 | Confirmed |  |
| A-049 | Confirmed |  |
| A-050 | Confirmed |  |
| A-051 | Confirmed |  |
| A-052 | Confirmed |  |
| A-053 | Confirmed |  |
| A-054 | Confirmed |  |
| A-055 | Confirmed |  |
| A-056 | Confirmed |  |
| A-057 | Confirmed |  |
| A-058 | Confirmed |  |
| A-059 | Confirmed |  |
| A-060 | Confirmed |  |
| A-061 | Confirmed |  |
| A-062 | Confirmed | Only matters on self-hosted runners; GitHub-hosted runners start clean. |
| A-063 | Confirmed |  |
| A-064 | Confirmed |  |
| A-065 | Confirmed |  |
| A-066 | Confirmed |  |
| A-067 | Confirmed |  |
| A-068 | Confirmed |  |
| A-069 | Confirmed |  |
| A-070 | Confirmed |  |
| A-071 | Confirmed |  |
| A-072 | Plausible | Depends on how GitHub validates a required secret mapped to an empty value. |
| A-073 | Confirmed |  |
| A-074 | Confirmed |  |
| A-075 | Confirmed |  |
| A-076 | Confirmed |  |
| A-077 | Confirmed |  |
| A-078 | Confirmed |  |
| A-079 | Confirmed |  |
| A-080 | Confirmed |  |
| A-081 | Confirmed |  |
| A-082 | Confirmed |  |
| A-083 | Confirmed |  |
| A-084 | Confirmed |  |
| A-085 | Confirmed |  |
| A-086 | Confirmed |  |
| A-087 | Confirmed |  |
| A-088 | Confirmed |  |
| A-089 | Confirmed |  |
| A-090 | Debatable | AGENTS.md writing rules target prose; a one-line status message with an arrow is arguably fine. |
| A-091 | Confirmed |  |
| A-092 | Confirmed |  |
| A-093 | Confirmed |  |
| A-094 | Partly false | `--remove-label` of a label that is merely absent from the issue does not fail. The step fails only if the label was deleted from the repo. |
| A-095 | Confirmed |  |
| A-096 | Confirmed |  |
| A-097 | Confirmed |  |
| A-098 | Confirmed |  |
| A-099 | Confirmed |  |
| A-100 | Confirmed |  |
| A-101 | Confirmed |  |
| A-102 | Confirmed |  |
| A-103 | Confirmed |  |
| A-104 | Confirmed |  |
| A-105 | Confirmed |  |
| A-106 | Confirmed |  |
| A-107 | Plausible | On GitHub-hosted Ubuntu runners PyYAML is usually preinstalled, so the fallback rarely runs. |
| A-108 | Confirmed |  |
| A-109 | Plausible | Collision on "Re-run failed jobs" with `upload-artifact@v4` is GitHub runtime behavior, not proven here. |
| A-110 | Confirmed |  |
| A-111 | Confirmed | Duplicate bullet confirmed. The extra claim in 02N-50 that adding a reviewer takes more than "two steps" is partly false: README:128 says the toggle must be wired into the matrix job. |
| A-112 | Confirmed |  |
| A-113 | Confirmed |  |
| A-114 | Partly false | The `orchestrate` workflow does run on every label move; only its `route` job is skipped. The README wording is loose, not wrong. |
| A-115 | Confirmed |  |
| A-116 | Confirmed |  |
| A-117 | Confirmed |  |
| A-118 | Confirmed |  |
| A-119 | Confirmed |  |
| A-120 | Confirmed |  |
| A-121 | Confirmed |  |
| A-122 | Confirmed |  |
| A-123 | Confirmed |  |
| A-124 | Confirmed |  |
| A-125 | Confirmed |  |
| A-126 | Confirmed |  |
| A-127 | Confirmed |  |
| A-128 | Confirmed |  |
| A-129 | Debatable | Style preference; `OUT-OF-SCOPE` is a documented contract string. |
| A-130 | Confirmed |  |
| A-131 | Confirmed |  |
| A-132 | Confirmed |  |
| A-133 | Confirmed |  |
| A-134 | Likely false positive | The gate job's 60-minute timeout ends the job before or as the one-hour app token expires, and the label steps run right after the watch. |
| A-135 | Confirmed |  |
| A-136 | Confirmed |  |
| A-137 | Confirmed |  |
| A-138 | Debatable | Product name vs. internal term; a style choice. |
| A-139 | Debatable | Label grammar is a style choice. |
| A-140 | Confirmed |  |
| A-141 | Confirmed |  |
| A-142 | Confirmed |  |
| A-143 | Debatable | The lowercase `ci` name is deliberate: it is a required check name. |
| A-144 | Confirmed |  |
