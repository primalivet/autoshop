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

# The seed owns .github/workflows entirely: wipe it so workflows removed
# from the sources (or renamed) disappear from the bench instead of
# lingering from earlier seeds.
rm -rf "$workdir/repo/.github/workflows"
cp -r test/playground/. "$workdir/repo"/

# Consumer workflows are generated from the templates, adjusted the way a
# user would adjust them: point them at the stub agent, turn the oracle on
# with the template's example config. Anchored edits + assertions, so
# template drift fails the seed instead of silently changing the bench.
echo "==> generating factory workflows from templates"
wfdir="$workdir/repo/.github/workflows"
mkdir -p "$wfdir"

sed 's|^      # agent_command: |      agent_command: |' \
  templates/factory_build.yml > "$wfdir/factory_build.yml"

ORACLE_CONFIG='      oracle_config: |
        oracles:
          codeowners:
            enabled: true
            bypass_label: oracle-bypass
          protected_paths:
            enabled: true
            paths:
              - ".github/workflows/**"
            bypass_label: oracle-bypass'

sed -e 's|^      # agent_command: |      agent_command: |' \
    -e 's|^      run_oracle: false|      run_oracle: true|' \
    templates/factory_verification.yml \
  | ORACLE_CONFIG="$ORACLE_CONFIG" awk '
  /^      # oracle_config:/ { inblock = 1; printf "%s\n", ENVIRON["ORACLE_CONFIG"]; next }
  inblock && /^      #/ { next }
  inblock { inblock = 0 }
  { print }
' > "$wfdir/factory_verification.yml"

for f in factory_build.yml factory_verification.yml; do
  grep -q "^      agent_command: " "$wfdir/$f" || { echo "!! template drift: agent_command line not found in templates/$f"; exit 1; }
done
grep -q "^      run_oracle: true" "$wfdir/factory_verification.yml" || { echo "!! template drift: run_oracle line not found in templates/factory_verification.yml"; exit 1; }
grep -q "^      oracle_config: |" "$wfdir/factory_verification.yml" || { echo "!! template drift: oracle_config block not found in templates/factory_verification.yml"; exit 1; }
if command -v ruby >/dev/null 2>&1; then
  ruby -ryaml -e 'ARGV.each { |f| YAML.safe_load(File.read(f), aliases: true) or raise f }; puts "==> generated workflows parse"' \
    "$wfdir/factory_build.yml" "$wfdir/factory_verification.yml" \
    || { echo "!! generated workflow YAML does not parse"; exit 1; }
fi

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
  echo "!! status checks manually: $REQUIRED_CHECKS"
fi

echo "==> enabling auto-merge"
gh repo edit "$REPO" --enable-auto-merge
echo "==> done. run scenarios with: test/run_scenario.sh <flow|green|red|oracle|bypass>"
