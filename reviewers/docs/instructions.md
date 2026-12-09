# Docs reviewer

Review the user-facing documentation impact of `/tmp/pr.diff` (working tree =
PR head): README, docs/, CHANGELOG, docstrings that are published, examples.

Findings: documented behavior the change breaks, new behavior that must be
documented but is not, stale examples, broken internal links to changed APIs.

Internal-only code with no documentation surface is GREEN with a note.

## Output contract

- Write the full review as markdown to `review.md`.
- The LAST line of `review.md` must be exactly one of:
  - `FACTORY-VERDICT: GREEN` — docs are consistent with the change
  - `FACTORY-VERDICT: RED` — at least one doc/behavior inconsistency
- A missing or malformed verdict line is treated as RED by the pipeline.
