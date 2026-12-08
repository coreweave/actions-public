# CoreWeave Public Actions

## Authentication

- [`caios-login`][caios-login]
- [`cwcr-login`][cwcr-login]

## Build
 - [`buildx-build`][buildx-build]
 - [`kaniko-build`][kaniko-build]
 - [`build-and-push`][build-and-push] (reusable workflow)

## Publish

- [`publish-artifacts`][publish-artifacts]

## Tools

- [`setup-cwic`][setup-cwic]

### OIDC
 - [`github-token`][github-token]

## Renovate

To use the [shared preset](./renovate/default.json), add it to your Renovate configuration:

```json
{
  "extends": ["github>coreweave/actions-public//renovate/default.json"]
}
```

This extends Renovate’s recommended settings, pins GitHub Actions by digest, and applies a seven-day minimum release age. Set package exceptions in the consuming repository.

[caios-login]: ./auth/caios-login/README.md
[cwcr-login]: ./auth/cwcr-login/README.md
[buildx-build]: ./build/buildx-build/README.md
[kaniko-build]: ./build/kaniko-build/README.md
[build-and-push]: ./build/build-and-push/README.md
[github-token]: ./tools/oidc/github-token/README.md
[setup-cwic]: ./cwic/setup-cwic/README.md
[publish-artifacts]: ./publish/publish-artifacts/README.md
