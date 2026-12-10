#!/usr/bin/env bash
# Seeds the autoshop playground repo: workflows, stub agent, labels, branch
# protection, secrets. Idempotent — re-running resets the bench content.
#
# usage: test/setup_playground.sh [owner/repo]
# env:
#   FACTORY_APP_ID            optional; when set with FACTORY_APP_PRIVATE_KEY,
#                             both stored as playground secrets. The workflows
#                             mint a GitHub App installation token from them,
#                             so factory activity is attributed to the app's
#                             bot identity, not a personal account.
#   FACTORY_APP_PRIVATE_KEY   path to the app's .pem private key file
#   MODEL_API_KEY             optional; stored when set (stub agents do not need it)
set -euo pipefail

cd "$(dirname "$0")/.."
REPO="${1:-primalivet/autoshop_playground}"
LABELS=(new triaged planned building done blocked oracle-bypass)
# Every check the bench produces, except the gate: the gate waits on
# required checks and would wait on itself if required.
REQUIRED_CHECKS=('["ci","verify / matrix","verify / oracle / oracle","verify / review (security) / review","verify / review (adversarial) / review","verify / review (code) / review","verify / review (comments) / review","verify / review (docs) / review","verify / automerge_risk / risk","verify / verdict"]')

echo "==> seeding $REPO"
gh repo view "$REPO" --json name >/dev/null || { echo "repo $REPO not found"; exit 1; }

workdir=$(mktemp -d)
trap 'rm -rf "$workdir"' EXIT
git clone -q "git@github.com:${REPO}.git" "$workdir/repo"

if [ -n "$(git -C "$workdir/repo" log --oneline 2>/dev/null | head -1)" ]; then
  echo "==> repo has commits; reseeding content"
else
  echo "==> empty repo; first commit becomes main"
  git -C "$workdir/repo" symbolic-ref HEAD refs/heads/main
fi

cp -r test/playground/. "$workdir/repo"/
git -C "$workdir/repo" add -A
git -C "$workdir/repo" -c user.name=autoshop-setup -c user.email=setup@autoshop.local \
  commit -q -m "Seed playground: factory workflows, stub agent, CI toggle" || echo "nothing to commit"
git -C "$workdir/repo" push -q -u origin HEAD:main
echo "==> content pushed"

for label in "${LABELS[@]}"; do
  gh label create "$label" --repo "$REPO" 2>/dev/null || true
done
echo "==> labels ready"

if [ -n "${FACTORY_APP_ID:-}" ] && [ -n "${FACTORY_APP_PRIVATE_KEY:-}" ]; then
  gh secret set FACTORY_APP_ID --repo "$REPO" --body "$FACTORY_APP_ID"
  gh secret set FACTORY_APP_PRIVATE_KEY --repo "$REPO" < "$FACTORY_APP_PRIVATE_KEY"
  echo "==> FACTORY_APP_ID / FACTORY_APP_PRIVATE_KEY secrets set"
else
  echo "!! FACTORY_APP_ID / FACTORY_APP_PRIVATE_KEY not set — the label chain will not run."
  echo "!! Set them with:"
  echo "!!   gh secret set FACTORY_APP_ID --repo $REPO --body <app id>"
  echo "!!   gh secret set FACTORY_APP_PRIVATE_KEY --repo $REPO < <path to .pem>"
fi
if [ -n "${MODEL_API_KEY:-}" ]; then
  gh secret set MODEL_API_KEY --repo "$REPO" --body "$MODEL_API_KEY"
  echo "==> MODEL_API_KEY secret set"
fi

echo "==> branch protection (required checks: ci, oracle)"
if gh api -X PUT "repos/$REPO/branches/main/protection" \
     --input - <<<"{
       \"required_status_checks\": {\"strict\": false, \"contexts\": $REQUIRED_CHECKS},
       \"enforce_admins\": false,
       \"required_pull_request_reviews\": null,
       \"restrictions\": null,
       \"allow_force_pushes\": true,
       \"allow_deletions\": false
     }" >/dev/null 2>&1; then
  echo "==> protection set"
else
  echo "!! could not set branch protection (needs admin). Set these required"
  echo "!! status checks manually: ci / ci, Verification oracle / oracle"
fi

echo "==> enabling auto-merge"
gh repo edit "$REPO" --enable-auto-merge
echo "==> done. run scenarios with: test/run_scenario.sh <flow|green|red|oracle|bypass>"
