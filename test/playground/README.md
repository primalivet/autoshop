# autoshop_playground

Bench repo for the [autoshop](https://github.com/primalivet/autoshop) software factory. The factory consumes this repo; a stub agent (`.github/factory/agent.py`) stands in for real model-backed agents so scenarios run deterministically and for free.

The factory workflows here (`factory_build.yml`, `factory_verification.yml`) are generated from the autoshop templates by `test/setup_playground.sh` — adjusted the same way a user would adjust them (stub agent command, oracle on with the example config).

Scenario markers:

- issue title `[wontfix]` — triage reports `OUT-OF-SCOPE` (issue goes to `blocked`)
- issue title `[stub-red]` — the build agent adds a `FAIL` file, which turns the `ci` check red on purpose
- PR title `[stub-red]` — reviews return RED

See `test/run_scenario.sh` in the autoshop repo for the scenario driver.
