#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
export ORG_ID=example SERVICE_ACCOUNT_UID=example OIDC_TOKEN=synthetic DURATION_SECONDS=300
GITHUB_ENV=$(mktemp)
export GITHUB_ENV
trap 'rm -f "$GITHUB_ENV"' EXIT
curl() {
  jq -e '.oidcToken == "synthetic" and .orgUid == "example" and .serviceAccountUid == "example" and .durationSeconds == "300"' >/dev/null || return 1
  printf '%s' "$RESPONSE"
  return "${STATUS:-0}"
}
export -f curl
export RESPONSE='{"bearerToken":"CW-SECRET-synthetic"}'
[[ $(bash login.sh) == '::add-mask::CW-SECRET-synthetic' ]]
[[ $(<"$GITHUB_ENV") == 'COREWEAVE_API_TOKEN=CW-SECRET-synthetic' ]]
reject() {
  : > "$GITHUB_ENV"
  if bash login.sh >/dev/null 2>&1; then exit 1; fi
  [[ ! -s $GITHUB_ENV ]]
}
STATUS=22 reject
DURATION_SECONDS=28801 reject
OIDC_TOKEN='' reject
for RESPONSE in '{}' 'invalid' '{"bearerToken":"CW-SECRET-x\nOTHER=1"}' '{"bearerToken":"wrong"}'; do
  reject
done
