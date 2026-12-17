# CoreWeave API login

Exchange a GitHub Actions OIDC token for a short-lived CoreWeave service account token. Subsequent steps in the same job can use `COREWEAVE_API_TOKEN`. The action does not refresh the token.

Use a trusted runner with Bash, curl and jq. Configure the GitHub issuer with audience `https://coreweave.com/iam`. Restrict the service account trust policy to the intended repository, workflow, ref and environment. Grant only the permissions the job needs.

```yaml
jobs:
  login:
    runs-on: ubuntu-latest
    permissions:
      id-token: write
    steps:
      - uses: coreweave/actions-public/auth/coreweave-api-login@<commit-sha>
        with:
          org-id: ${{ vars.COREWEAVE_ORG_ID }}
          service-account-uid: ${{ vars.COREWEAVE_SERVICE_ACCOUNT_UID }}
          duration-seconds: "300"
```

Replace `<commit-sha>` with a reviewed commit containing this action. Both identifiers are required. Use the server-assigned UID, not the account name. The optional lifetime defaults to 3600 seconds. Never run untrusted code in a job that can request credentials.
