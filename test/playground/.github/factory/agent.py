#!/usr/bin/env python3
"""Stub agent for the autoshop playground.

Deterministic, no model. Driven by markers so scenarios can steer outcomes:
  - issue title containing [wontfix]  -> triage reports OUT-OF-SCOPE
  - issue title containing [stub-red] -> build adds a FAIL file (CI goes red)
  - PR title containing [stub-red]    -> review verdict is RED
Everything else is GREEN and boring, on purpose.
"""
import json
import os
import subprocess

ASSIGNMENT = os.environ["ASSIGNMENT"]
REVIEWER = os.environ.get("REVIEWER", "")
ISSUE = os.environ.get("ISSUE_NUMBER", "")
PR = os.environ.get("PR_NUMBER", "")
OUTPUT = os.environ["FACTORY_OUTPUT"]


def gh(*args):
    return subprocess.run(["gh", *args], capture_output=True, text=True, check=True).stdout


def write(text):
    with open(OUTPUT, "w") as f:
        f.write(text if text.endswith("\n") else text + "\n")


def issue_title():
    return gh("issue", "view", ISSUE, "--json", "title", "--jq", ".title")


def pr_title():
    return gh("pr", "view", PR, "--json", "title", "--jq", ".title")


def run(cmd):
    subprocess.run(cmd, check=True)


def triage():
    title = issue_title()
    if "[wontfix]" in title.lower():
        write("OUT-OF-SCOPE\nStub triage: the issue asks for a non-viable change.")
    else:
        write(f"Stub triage for '{title.strip()}': viable, reproduce by running the scenario.")


def plan():
    write("Stub plan:\n1. let the build agent make a change\n2. let the gate judge it")


def build():
    branch = f"stub/issue-{ISSUE}"
    title = issue_title()
    run(["git", "config", "user.name", "autoshop-stub"])
    run(["git", "config", "user.email", "stub@autoshop.local"])

    existing = gh("pr", "list", "--head", branch, "--state", "open",
                  "--json", "number", "--jq", ".[0].number").strip()
    if existing:
        # Gate retry: iterate on the branch we already own. An empty commit
        # still synchronizes the PR, so the gate re-judges it. That works
        # because the push uses the App token (GH_TOKEN): a push made with
        # the default GITHUB_TOKEN would start no workflow runs.
        run(["git", "fetch", "-q", "origin", branch])
        run(["git", "checkout", "-q", branch])
        run(["git", "commit", "-q", "--allow-empty", "-m", f"stub retry for #{ISSUE}"])
        run(["git", "push", "-q", "origin", branch])
        print(f"pr_number={existing}")
        return

    run(["git", "checkout", "-B", branch])
    with open(f"stub-{ISSUE}.txt", "w") as f:
        f.write(f"stub change for issue {ISSUE}\n")
    if "[stub-red]" in title.lower():
        with open("FAIL", "w") as f:
            f.write("red on purpose\n")
    run(["git", "add", "-A"])
    run(["git", "commit", "-q", "-m", f"stub changes for #{ISSUE}"])
    run(["git", "push", "-q", "-u", "origin", branch])
    url = gh("pr", "create", "--head", branch,
             "--title", f"[stub] changes for #{ISSUE}",
             "--body", f"Closes #{ISSUE}")
    print(f"pr_number={url.rstrip('/').rsplit('/', 1)[-1]}")


def review():
    red = "[stub-red]" in pr_title().lower()
    verdict = "RED" if red else "GREEN"
    write(f"Stub review ({REVIEWER}): nothing to report.\n\nFACTORY-VERDICT: {verdict}")


def risk_analysis():
    context = open(os.environ.get("FACTORY_CONTEXT", "")).read() if os.environ.get("FACTORY_CONTEXT") else ""
    verdict = "RED" if ": RED" in context else "GREEN"
    write(f"Stub risk analysis: verdicts in context decide.\n\nFACTORY-VERDICT: {verdict}")


HANDLERS = {"triage": triage, "plan": plan, "build": build,
            "review": review, "risk_analysis": risk_analysis}

if __name__ == "__main__":
    HANDLERS[ASSIGNMENT]()
