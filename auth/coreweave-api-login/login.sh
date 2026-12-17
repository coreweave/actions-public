#!/usr/bin/env bash
set -euo pipefail

: "${OIDC_TOKEN:?Grant id-token: write to the job}" "${ORG_ID:?Missing org-id}" "${SERVICE_ACCOUNT_UID:?Missing service-account-uid}"
if ! [[ $DURATION_SECONDS =~ ^[1-9][0-9]{0,4}$ ]] || (( DURATION_SECONDS > 28800 )); then
  echo '::error::Expected a positive token lifetime of at most 28800 seconds.' >&2
  exit 1
fi

# Keep credentials out of command arguments and never print the response body.
if ! token=$(
  jq -n '{oidcToken: env.OIDC_TOKEN, orgUid: env.ORG_ID, serviceAccountUid: env.SERVICE_ACCOUNT_UID, durationSeconds: env.DURATION_SECONDS}' |
    curl -q --silent --show-error --fail --max-time 30 -H 'Content-Type: application/json' --data-binary @- \
      https://api.coreweave.com/v1alpha/auth/serviceAccounts:serviceAccountOidcAuth |
    jq -esr 'select(length == 1) | .[0].bearerToken | strings | select(startswith("CW-SECRET-") and length > 10 and (test("[[:space:][:cntrl:]%]") | not))'
); then
  echo '::error::CoreWeave login failed. Check the account, trust policy and token lifetime.' >&2
  exit 1
fi
printf '::add-mask::%s\n' "$token"
printf 'COREWEAVE_API_TOKEN=%s\n' "$token" >> "$GITHUB_ENV"
