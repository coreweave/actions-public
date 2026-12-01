# Build & Push to GHCR Workflow
A reusable workflow that builds a multi-arch image and pushes it to the calling repository's GitHub Container Registry
(GHCR) namespace. It needs no secrets: it authenticates with the job's own `GITHUB_TOKEN`.

Each architecture is built on a runner of that architecture with [`buildx-build`][buildx-build], and no QEMU is
registered. A final job joins the per-architecture images under every requested tag.

## Usage
The calling job must grant `contents: read` and `packages: write`. The image is pushed as
`ghcr.io/<owner>/<repository>/<name>`, in lowercase.

- A package this workflow creates is linked to the calling repository. Check its visibility after the first push:
  depending on the organization's settings it can be public, as it is for this repository's own test image.
- A package that already exists must give the calling repository's Actions write access, or the push is denied.
- Do not pass `--platform` in `buildx-args`: each job builds for the architecture of its own runner.

```yaml
jobs:
  image:
    permissions:
      contents: read
      packages: write
    uses: coreweave/actions-public/.github/workflows/build-and-push.yaml@main
    with:
      # Description: The name of the image.
      # Required: true
      name: ""

      # Description: The docker build context.
      # Required: true
      context: ""

      # Description: The dockerfile to build.
      # Required: true
      dockerfile: ""

      # Description: A comma- or newline-separated list of image tags.
      # Required: true
      tags: ""

      # Description: Additional arguments to pass to `buildx build`.
      # Required: false
      # Default: ""
      buildx-args: ""

      # Description: Whether to reuse layers through a registry cache.
      # Required: false
      # Default: true
      cache: true

      # Description: Where the registry cache is stored, as a repository with an optional tag.
      # "-<architecture>" is appended to the tag.
      # Required: false
      # Default: the tag "buildcache" in the image's repository
      cache-ref: ""

      # Description: Which layers the registry cache holds: "max" for every build stage, "min" for only the pushed image.
      # Required: false
      # Default: "max"
      cache-mode: "max"

      # Description: Newline-separated driver options for the builder each build job creates.
      # Required: false
      # Default: ""
      driver-opts: ""

      # Description: How many times to retry when GHCR rejects a request with a rate limit (HTTP 429) or,
      # in the join step, does not answer in time. 0 turns retrying off.
      # Required: false
      # Default: 5
      rate-limit-retries: 5

      # Description: A JSON list of the architectures to build and the runner of that architecture to build each on.
      # Required: false
      # Default: amd64 on cw-static-pub-x64-4c and arm64 on cw-static-pub-arm-4c
      runners: '[{"arch":"amd64","runner":"cw-static-pub-x64-4c"},{"arch":"arm64","runner":"cw-static-pub-arm-4c"}]'
```

The `cw-static-pub-*` runners are available only to CoreWeave repositories that have been given access to them.
Elsewhere, pass your own. The supported architectures are `amd64` and `arm64`, each runner must really be of the
architecture it is listed under, and the runners need Docker with buildx and `jq`:

```yaml
    with:
      runners: '[{"arch":"amd64","runner":"ubuntu-24.04"},{"arch":"arm64","runner":"ubuntu-24.04-arm"}]'
```

## Overrides
Every `buildx build` option goes through `buildx-args` unchanged, for example `--target`, `--build-arg` or `--sbom`.
Leave `--platform` out, as above.

The cache inputs are handed to [`buildx-build`][buildx-build-cache], which documents them in full:

| To | Set |
|---|---|
| Cache only the layers of the pushed image | `cache-mode: "min"` |
| Store the cache somewhere else | `cache-ref: ghcr.io/acme/app/cache` |
| Share one cache between several images built from the same Dockerfile | the same `cache-ref`, e.g. `ghcr.io/acme/app/cache:backend`, on each call |
| Build without a cache | `cache: false` |
| Take full control | `--cache-from` and `--cache-to` in `buildx-args`. Both architectures then use the same cache location |

> [!WARNING]
> The default `cache-mode: "max"` stores the layers of every build stage, and a GHCR package created from a public
> repository can be public. If an intermediate stage holds something that must not be published, set
> `cache-mode: "min"`.

## Rate Limits
GHCR allows 2000 requests a minute. A workflow that calls this one for many images at once can exceed that, and GHCR
then rejects a push with HTTP 429, or stops answering logins in time. Both the builds and the final join wait and try
again on a 429, up to `rate-limit-retries` times, with a randomised wait that grows on each attempt. The join also
retries its login and its pushes when the connection to GHCR times out.

If a workflow still runs out of retries, lower how many calls run at once with `strategy.max-parallel` on the calling
job.

## Outputs
| Output | Description |
|---|---|
| `tags` | A JSON list of the multi-arch image references, one per requested tag, e.g. `["ghcr.io/acme/app/api:1.2.3"]` |
| `digest` | The digest of the multi-arch image those references point to |

## What Gets Pushed
For `name: api` and `tags: 1.2.3, latest` in the repository `acme/app`:

- `ghcr.io/acme/app/api:1.2.3` and `ghcr.io/acme/app/api:latest`, the multi-arch image.
- `ghcr.io/acme/app/api:1.2.3-amd64` and `ghcr.io/acme/app/api:1.2.3-arm64`, the per-architecture images it is joined from.
  They are named after the first tag.
- `ghcr.io/acme/app/api:buildcache-amd64` and `ghcr.io/acme/app/api:buildcache-arm64`, the
  [build cache][buildx-build-cache] of each architecture, unless `buildx-args` carries its own cache flags.

The multi-arch image is joined from the exact images this run built, so two runs pushing the same tag at once cannot
mix architectures from different commits. Which run's image a shared tag such as `latest` ends up on is still decided
by which finishes last; give the calling job a `concurrency` group if that order matters.

Pull requests from forks and from Dependabot get a read-only token and cannot push, so skip the calling job for them:

```yaml
    if: github.event_name != 'pull_request' || (github.event.pull_request.head.repo.full_name == github.repository && github.actor != 'dependabot[bot]')
```

[buildx-build]: ../buildx-build/README.md
[buildx-build-cache]: ../buildx-build/README.md#build-cache
