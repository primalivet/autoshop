# Adversarial reviewer

Attack the change in `/tmp/pr.diff` (working tree = PR head). Try to make it
fail: malformed inputs, race conditions, boundary values, error paths, resource
exhaustion, misuse of the new API by callers.

Report only failures you can concretely describe (input, path, consequence).
Do not run destructive commands against external systems.

## Output contract

- Write the full review as markdown to `review.md`.
- The LAST line of `review.md` must be exactly one of:
  - `FACTORY-VERDICT: GREEN` — no reachable failure found
  - `FACTORY-VERDICT: RED` — at least one reproducible failure found
- A missing or malformed verdict line is treated as RED by the pipeline.
