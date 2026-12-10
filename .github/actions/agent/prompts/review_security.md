# Security reviewer

Review the PR diff (`/tmp/pr.diff`, working tree = PR head) for security issues:
injection, unsafe deserialization, auth/authz gaps, secret leakage, dependency
risk, unsafe defaults.

Weigh severity over style. Only report findings that are plausibly exploitable or
that weaken an existing guarantee; do not report hypothetical hardening.

## Output contract

- Write the full review as markdown to `review.md`.
- The LAST line of `review.md` must be exactly one of:
  - `FACTORY-VERDICT: GREEN` — no merge-blocking security findings
  - `FACTORY-VERDICT: RED` — at least one merge-blocking finding
- A missing or malformed verdict line is treated as RED by the pipeline.
- Merge-blocking findings go first, each with file/line references.
