#!/usr/bin/env python3
"""Default factory agent harness.

One process per assignment. All workflow context arrives as environment
variables; outputs are files. See action.yml in this directory for the full
env contract. Prompt assets live in prompts/ next to this file.

Output contract per assignment:
  triage         markdown report; first line "OUT-OF-SCOPE" when not viable
  plan           markdown implementation plan
  review         markdown review whose last line is "FACTORY-VERDICT: GREEN|RED"
  risk_analysis  merge-risk summary ending in the same verdict line;
                 strict: any RED reviewer verdict forces RED
  build          not supported by the default agent — provide agent_command
"""
import json
import os
import re
import sys
import urllib.error
import urllib.request

ASSIGNMENT = os.environ.get("ASSIGNMENT", "")
REVIEWER = os.environ.get("REVIEWER", "")
MODEL = os.environ.get("MODEL", "")
API_BASE = os.environ.get("MODEL_API_BASE", "https://api.mistral.ai/v1").rstrip("/")
API_KEY = os.environ.get("MODEL_API_KEY", "")
ISSUE_JSON = os.environ.get("FACTORY_ISSUE_JSON", "")
PR_DIFF = os.environ.get("FACTORY_PR_DIFF", "")
CONTEXT = os.environ.get("FACTORY_CONTEXT", "")
OUTPUT = os.environ["FACTORY_OUTPUT"]
HOME = os.environ.get("FACTORY_HOME", ".")
VERDICT_RE = re.compile(r"FACTORY-VERDICT:\s*(GREEN|RED)\s*$", re.MULTILINE)


def fail(msg):
    print(f"::error::{msg}", file=sys.stderr)
    sys.exit(1)


def read(path):
    if path and os.path.exists(path):
        with open(path) as f:
            return f.read()
    return ""


def call_model(system, user):
    if not MODEL or not API_KEY:
        fail("MODEL and MODEL_API_KEY must be set for the default agent. "
             "Set them in the consuming workflow, or provide agent_command "
             "to run your own agent.")
    req = urllib.request.Request(
        f"{API_BASE}/chat/completions",
        data=json.dumps({
            "model": MODEL,
            "messages": [
                {"role": "system", "content": system},
                {"role": "user", "content": user},
            ],
        }).encode(),
        headers={"Authorization": f"Bearer {API_KEY}",
                 "Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(req, timeout=300) as r:
            return json.load(r)["choices"][0]["message"]["content"]
    except urllib.error.HTTPError as e:
        fail(f"model call failed: HTTP {e.code}: {e.read().decode()[:500]}")


def assignment_prompt(assignment):
    """Assignment prompts live next to the action, prefixed by intended use."""
    file_by_assignment = {"triage": "issue_triage", "plan": "issue_plan"}
    name = file_by_assignment.get(assignment)
    if name is None:
        fail(f"no prompt asset for assignment '{assignment}'")
    path = os.path.join(HOME, "prompts", f"{name}.md")
    if not os.path.exists(path):
        fail(f"missing prompt asset: {path}")
    return read(path)


def reviewer_prompt():
    """Reviewer prompts are flat files named review_<lens>.md."""
    name = REVIEWER.replace("-", "_")
    path = os.path.join(HOME, "prompts", f"review_{name}.md")
    if not os.path.exists(path):
        fail(f"missing reviewer instructions: {path}")
    return read(path)


def write_report(text, verdict=None):
    """Write the report, ensuring the verdict is the last line when required."""
    if verdict is not None:
        found = VERDICT_RE.findall(text)
        if found:
            text = VERDICT_RE.sub("", text).rstrip()
        text = f"{text}\n\nFACTORY-VERDICT: {verdict}\n"
    if not text.endswith("\n"):
        text += "\n"
    with open(OUTPUT, "w") as f:
        f.write(text)


def extract_verdict(text):
    found = VERDICT_RE.findall(text)
    return found[-1] if found else "RED"


def issue_context():
    if not os.path.exists(ISSUE_JSON):
        fail(f"issue context file not found: {ISSUE_JSON}")
    with open(ISSUE_JSON) as f:
        issue = json.load(f)
    comments = "\n\n".join(
        f"--- comment by {c.get('author', {}).get('login', '?')} ---\n{c.get('body', '')}"
        for c in issue.get("comments", [])
    )
    return f"Issue: {issue.get('title', '')}\n\n{issue.get('body', '')}\n\n{comments}"


def do_triage():
    write_report(call_model(
        assignment_prompt("triage"),
        issue_context(),
    ))


def do_plan():
    write_report(call_model(
        assignment_prompt("plan"),
        issue_context(),
    ))


def do_review():
    text = call_model(
        reviewer_prompt(),
        f"Pull request diff:\n\n{read(PR_DIFF) or '(empty diff)'}\n\n"
        "GH_TOKEN is set in the environment; you may use `gh` commands to "
        "inspect the pull request for more context.",
    )
    write_report(text, verdict=extract_verdict(text))


def do_risk_analysis():
    ctx = read(CONTEXT)
    reds = [line for line in ctx.splitlines()
            if line.strip().startswith("- ") and ": RED" in line]
    base = (f"Reviewer verdicts and review comments:\n\n{ctx or '(no reviewer output)'}\n\n"
            f"Pull request diff:\n\n{read(PR_DIFF) or '(empty diff)'}")
    if reds:
        # Strict policy: any RED reviewer verdict forces RED, mechanically.
        write_report(
            f"Reviewer verdicts:\n\n{ctx}\n\n"
            "At least one reviewer verdict is RED; the merge is held. "
            "Summaries above explain what must change.\n",
            verdict="RED",
        )
        return
    text = call_model(
        reviewer_prompt(),
        base + "\n\nWrite the merge-risk summary. If uncertain, the verdict "
               "is RED. End with exactly: FACTORY-VERDICT: GREEN or FACTORY-VERDICT: RED",
    )
    write_report(text, verdict=extract_verdict(text))


def do_build():
    fail("The default agent cannot implement code. Provide agent_command "
         "to run your build agent.")


HANDLERS = {
    "triage": do_triage,
    "plan": do_plan,
    "review": do_review,
    "risk_analysis": do_risk_analysis,
    "build": do_build,
}

if __name__ == "__main__":
    handler = HANDLERS.get(ASSIGNMENT)
    if handler is None:
        fail(f"unknown ASSIGNMENT '{ASSIGNMENT}'. "
             f"Expected one of: {', '.join(sorted(HANDLERS))}")
    handler()
