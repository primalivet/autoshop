#!/usr/bin/env python3
"""Factory agent skeleton.

Copy this file into your repo (suggested: .github/factory/agent.py), point
agent_command at it, and fill in the handlers you want to own. Handlers you
leave untouched should raise so the gap is visible, not silent.

Contract:
  env in:   ASSIGNMENT, REVIEWER, PR_NUMBER, ISSUE_NUMBER, MODEL,
            MODEL_API_KEY, GH_TOKEN, FACTORY_ISSUE_JSON, FACTORY_PR_DIFF,
            FACTORY_CONTEXT, FACTORY_OUTPUT
  files out (path in FACTORY_OUTPUT):
    triage         markdown report; first line "OUT-OF-SCOPE" when not viable
    plan           markdown implementation plan
    review         markdown review; last line "FACTORY-VERDICT: GREEN|RED"
    risk_analysis  merge-risk summary; same verdict line convention
  stdout (build only): final line "pr_number=<n>"

GH_TOKEN is a GitHub App token. It is read-only for every assignment except
build. For build it can push and open pull requests, and git is already set
up to push with it: use plain `git push`, not a credential of your own, or
the pull request's checks will not start.
"""
import json
import os
import urllib.request

ASSIGNMENT = os.environ["ASSIGNMENT"]
REVIEWER = os.environ.get("REVIEWER", "")
MODEL = os.environ.get("MODEL", "")
API_KEY = os.environ.get("MODEL_API_KEY", "")
ISSUE_JSON = os.environ.get("FACTORY_ISSUE_JSON", "")
PR_DIFF = os.environ.get("FACTORY_PR_DIFF", "")
CONTEXT = os.environ.get("FACTORY_CONTEXT", "")
OUTPUT = os.environ["FACTORY_OUTPUT"]


def call_model(system, user):
    """Replace with your SDK, CLI, or internal service."""
    raise NotImplementedError("wire up your model client here")


def read(path):
    if path and os.path.exists(path):
        with open(path) as f:
            return f.read()
    return ""


def write_output(text):
    with open(OUTPUT, "w") as f:
        f.write(text)


def triage():
    issue = json.load(open(ISSUE_JSON))
    raise NotImplementedError("write the report to OUTPUT; "
                              "first line OUT-OF-SCOPE when not viable")


def plan():
    raise NotImplementedError("write the implementation plan to OUTPUT")


def build():
    # Implement on a branch, push with plain `git push` (git already uses
    # GH_TOKEN), open/update a PR containing
    # f"Closes #{os.environ['ISSUE_NUMBER']}", then print the number:
    # print(f"pr_number={n}")
    raise NotImplementedError("run your coding agent here")


def review():
    diff = read(PR_DIFF)
    body = call_model(f"You are the {REVIEWER} reviewer.", f"PR diff:\n{diff}")
    verdict = "RED" if "serious" in body.lower() else "GREEN"  # toy policy
    write_output(f"## Review ({REVIEWER})\n\n{body}\n\nFACTORY-VERDICT: {verdict}\n")


def risk_analysis():
    # CONTEXT holds reviewer verdicts + their latest PR comments. Strict
    # default: any RED forces RED.
    if ": RED" in read(CONTEXT):
        write_output("A reviewer verdict is RED; merge held.\n\n"
                     "FACTORY-VERDICT: RED\n")
        return
    raise NotImplementedError("aggregate reviews and write the verdict")


HANDLERS = {"triage": triage, "plan": plan, "build": build,
            "review": review, "risk_analysis": risk_analysis}

if __name__ == "__main__":
    HANDLERS[ASSIGNMENT]()
