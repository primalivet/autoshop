#!/usr/bin/env bash
# Runs end-to-end scenarios against the autoshop playground. Each scenario
# creates real issues/PRs and polls for the factory's observable outcomes.
#
# usage: test/run_scenario.sh <flow|green|red|oracle|bypass>
set -euo pipefail

REPO="${AUTOSHOP_PLAYGROUND:-primalivet/autoshop_playground}"
SCENARIO="${1:-}"
STAMP=$(date +%s)

die() { echo "error: $*" >&2; exit 1; }
usage() {
  cat <<'EOF'
usage: run_scenario.sh <scenario>
  flow     issue chain: new -> triaged -> planned -> building + opened PR
  green    linked PR with green CI -> issue done
  red      linked PR with failing CI -> 2 retries -> blocked
  oracle   PR touching an owned/protected path -> blocked without retries
  bypass   oracle failure + oracle-bypass label -> issue done
EOF
  exit 1
}
[ -n "$SCENARIO" ] || usage

issue_label() { gh issue view "$1" --repo "$REPO" --json labels --jq '.labels[].name' | grep -qx "$2"; }
pr_label()    { gh pr view "$1" --repo "$REPO" --json labels --jq '.labels[].name' | grep -qx "$2"; }
pr_open_for_issue() {
  [ "$(gh pr list --repo "$REPO" --state open --search "Closes #$1" --json number --jq 'length')" -ge 1 ]
}

wait_for() { # <description> <timeout_seconds> <cmd...>
  local desc="$1" timeout="$2"; shift 2
  local deadline=$(( $(date +%s) + timeout ))
  echo "-- waiting (max ${timeout}s): $desc"
  while [ "$(date +%s)" -lt "$deadline" ]; do
    if "$@" >/dev/null 2>&1; then echo "ok: $desc"; return 0; fi
    sleep 10
  done
  die "timeout: $desc"
}

create_issue() { # <title> [label]
  local url label="${2:-}"
  if [ -n "$label" ]; then
    url=$(gh issue create --repo "$REPO" --title "$1" --body "autoshop scenario $STAMP" --label "$label")
  else
    url=$(gh issue create --repo "$REPO" --title "$1" --body "autoshop scenario $STAMP")
  fi
  echo "${url##*/}"
}

open_pr() { # <branch> <title> <body> <command...>  (command mutates a checkout)
  local branch="$1" title="$2" body="$3"; shift 3
  local dir; dir=$(mktemp -d); trap "rm -rf $dir" RETURN
  gh repo clone -q "$REPO" "$dir/repo"
  git -C "$dir/repo" config user.name "autoshop-scenario"
  git -C "$dir/repo" config user.email "scenario@autoshop.local"
  git -C "$dir/repo" checkout -q -b "$branch"
  ( cd "$dir/repo" && "$@" )
  git -C "$dir/repo" add -A
  git -C "$dir/repo" commit -q -m "$title"
  git -C "$dir/repo" push -q -u origin "$branch"
  gh pr create --repo "$REPO" --head "$branch" --title "$title" --body "$body"
}

edit_note()  { echo "scenario edit $STAMP $(date)" >> docs/note.md; }
add_fail()   { touch FAIL; }
add_protected() { mkdir -p protected && echo "secret-ish" > protected/owned.txt; }

case "$SCENARIO" in
  flow)
    n=$(create_issue "factory flow $STAMP" new)
    wait_for "issue #$n reaches building" 900 issue_label "$n" building
    wait_for "PR opened for issue #$n" 120 pr_open_for_issue "$n"
    echo "PASS: flow (issue #$n)"
    ;;
  green)
    n=$(create_issue "factory green $STAMP")
    pr=$(open_pr "scenario/green-$STAMP" "green scenario" "Closes #$n" edit_note)
    wait_for "issue #$n -> done" 1200 issue_label "$n" done
    echo "PASS: green (issue #$n, PR #$pr)"
    ;;
  red)
    n=$(create_issue "factory red $STAMP [stub-red]")
    pr=$(open_pr "scenario/red-$STAMP" "red scenario [stub-red]" "Closes #$n" add_fail)
    wait_for "issue #$n -> blocked" 2400 issue_label "$n" blocked
    echo "PASS: red (issue #$n, PR #$pr)"
    ;;
  oracle)
    n=$(create_issue "factory oracle $STAMP")
    pr=$(open_pr "scenario/oracle-$STAMP" "oracle scenario" "Closes #$n" add_protected)
    wait_for "oracle-failed label on PR #$pr" 900 pr_label "$pr" oracle-failed
    wait_for "issue #$n -> blocked (no retries)" 600 issue_label "$n" blocked
    echo "PASS: oracle (issue #$n, PR #$pr)"
    ;;
  bypass)
    n=$(create_issue "factory bypass $STAMP")
    pr=$(open_pr "scenario/bypass-$STAMP" "bypass scenario" "Closes #$n" add_protected)
    wait_for "oracle-failed label on PR #$pr" 900 pr_label "$pr" oracle-failed
    gh pr edit "$pr" --repo "$REPO" --add-label oracle-bypass
    wait_for "issue #$n -> done after bypass" 1200 issue_label "$n" done
    echo "PASS: bypass (issue #$n, PR #$pr)"
    ;;
  *) usage ;;
esac
