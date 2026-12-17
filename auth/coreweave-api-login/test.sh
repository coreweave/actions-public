#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export GITHUB_ENV="$tmp/env" ORG_ID=example SERVICE_ACCOUNT_UID=test-uid OIDC_TOKEN=synthetic DURATION_SECONDS=300
export RESPONSE='{"bearerToken":"CW-SECRET-synthetic"}'

curl() {
  touch "$tmp/request"
  [[ $* != *synthetic* && ${!#} == https://api.coreweave.com/v1alpha/auth/serviceAccounts:serviceAccountOidcAuth ]] || return 1
  jq -e '. == {oidcToken:"synthetic",orgUid:"example",serviceAccountUid:"test-uid",durationSeconds:"300"}' >/dev/null || return 1
  printf '%s' "$RESPONSE"
  return "${STATUS:-0}"
}
export tmp
export -f curl

printf 'EXISTING=value\n' > "$GITHUB_ENV"
bash login.sh > "$tmp/log" 2>&1
[[ $(<"$tmp/log") == '::add-mask::CW-SECRET-synthetic' ]]
[[ $(<"$GITHUB_ENV") == $'EXISTING=value\nCOREWEAVE_API_TOKEN=CW-SECRET-synthetic' ]]
echo 'PASS: request, masking and environment preservation'

reject() {
  rm -f "$tmp/request"
  printf 'EXISTING=value\n' > "$GITHUB_ENV"
  if bash login.sh > "$tmp/log" 2>&1; then echo "Unexpected success: $1"; exit 1; fi
  [[ $(<"$GITHUB_ENV") == 'EXISTING=value' ]]
  if grep -qE 'synthetic|CW-SECRET|bearerToken' "$tmp/log"; then echo "Response leaked: $1"; exit 1; fi
  if [[ $1 == missing\ * && $1 != 'missing token' || $1 == invalid\ lifetime:* ]]; then
    [[ ! -e $tmp/request ]]
  else
    [[ -e $tmp/request ]]
  fi
  echo "PASS: $1"
}
STATUS=22 reject 'HTTP failure with response body'
OIDC_TOKEN='' reject 'missing OIDC token'
ORG_ID='' reject 'missing organization'
SERVICE_ACCOUNT_UID='' reject 'missing service account'
for duration in 0 -1 28801 1.5 invalid; do
  DURATION_SECONDS=$duration reject "invalid lifetime: $duration"
done
RESPONSE='{}' reject 'missing token'
RESPONSE='invalid' reject 'invalid JSON'
RESPONSE='{"bearerToken":42}' reject 'non-string token'
RESPONSE='{"bearerToken":"CW-SECRET-x\nOTHER=1"}' reject 'environment injection'
RESPONSE='{"bearerToken":"CW-SECRET-x%0A"}' reject 'workflow command escape'
RESPONSE='{"bearerToken":"wrong"}' reject 'invalid token prefix'
RESPONSE="$RESPONSE$RESPONSE" reject 'multiple responses'
