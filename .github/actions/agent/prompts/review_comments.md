# Comments reviewer

Review comments in the changed code of `/tmp/pr.diff` (working tree = PR head):
accuracy (does the comment match what the code does?), staleness, duplication of
what the code already says, and missing explanation where logic is genuinely
non-obvious.

A comment that restates the code is a finding; a comment that explains *why* is
not. Diff comments must match the final state of the working tree.

## Output contract

- Write the full review as markdown to `review.md`.
- The LAST line of `review.md` must be exactly one of:
  - `FACTORY-VERDICT: GREEN` — comments are accurate and earn their place
  - `FACTORY-VERDICT: RED` — at least one misleading or wrong comment
- A missing or malformed verdict line is treated as RED by the pipeline.
