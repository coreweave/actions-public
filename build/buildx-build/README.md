# `buildx` Build & Push Action
A CoreWeave Action that uses [`buildx` via BuildKit][buildx-link] to build an image and push it to a container registry.

The action creates a `docker-container` builder inside the job, so it needs a runner with Docker and no access to any external BuildKit endpoint.
This supports the latest Docker features and multi-arch image builds.

## Usage
> [!NOTE]
> If `docker-config` is not provided, `registry`, `username` and `password` will be used for authentication. `username` and `password` credentials should be stored as [repository secrets][repo-secrets-link].
>
> If `docker-config` input is provided, it will be used as the default regardless of registry authentication inputs.
>
> If you need to authenticate with *more than one registry*, you must use the `docker-config` input.

For an exhaustive list of options you can provide to `buildx-args:`, please reference the [`buildx build` options docs][].

```yaml
- uses: coreweave/actions-public/build/buildx-build@main
  with:
    # Description: A directory containing a Dockerfile which buildx will use to build your image.
    # Required: true
    # Default: ""
    context: ""

    # Description: A comma- or newline-separated list of tags.
    # Required: true
    # Default: ""
    tags: ""

    # Description: Filepath resolving to the Dockerfile to use.
    # Required: true
    dockerfile: ""

    # Description: Extra arguments to pass to the `buildx build` command.
    # Required: false
    # Default: ""
    buildx-args: ""

    # Description: Newline-separated driver options for the in-job docker-container builder (e.g. network=host).
    # Required: false
    # Default: ""
    driver-opts: ""

    # Description: Whether to register QEMU emulators before building. Set to "true" only to build for an architecture other than the runner's.
    # Required: false
    # Default: "false"
    setup-qemu: "false"

    # Description: Whether to reuse layers through a registry cache.
    # Ignored when buildx-args already has --cache-from or --cache-to.
    # Required: false
    # Default: "true"
    cache: "true"

    # Description: Where the registry cache is stored, as a repository with an optional tag.
    # "-<runner architecture>" is appended to the tag.
    # Required: false
    # Default: the tag "buildcache" in the repository of the first entry in `tags`
    cache-ref: ""

    # Description: Which layers the registry cache holds: "max" for every build stage, "min" for only the pushed image.
    # Required: false
    # Default: "max"
    cache-mode: "max"

    # Description: How many times to retry when a registry answers with a rate limit (HTTP 429) or a connection drops
    # during the build. "0" turns retrying off.
    # Required: false
    # Default: "5"
    rate-limit-retries: "5"

    # Description: A Docker configuration file which buildx will use to authenticate to a container registry to push your image.
    # NOTE: This option takes precedence even if username and password are provided.
    # Required: false
    # Default: ""
    docker-config: ""

    # Description: The URL to the container registry.
    # Required: false
    # Default: ""
    registry: ""

    # Description: The username to authenticate to the container registry, stored as a repository secret.
    # Required: false
    # Default: ""
    username: ${{ secrets.YOUR_REGISTRY_USERNAME }}

    # Description: The password to authenticate to the container registry, stored as a repository secret.
    # Required: false
    # Default: ""
    password: ${{ secrets.YOUR_REGISTRY_PASSWORD }}
```

## Multi-arch Builds
By default the action builds for the architecture of the runner it is on and sets up no emulation.

### Native Builds Per Architecture
Build each architecture on a runner of that architecture, then join the results into one tag.
Each build job pushes its own tag; a final job creates the multi-arch tag from them with
[`docker buildx imagetools create`][imagetools-create-docs].

```yaml
jobs:
  build:
    strategy:
      matrix:
        include:
          - runner: cw-static-pub-x64-4c
            arch: amd64
          - runner: cw-static-pub-arm-4c
            arch: arm64
    runs-on: ${{ matrix.runner }}
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      - uses: coreweave/actions-public/build/buildx-build@main
        with:
          context: .
          dockerfile: Dockerfile
          tags: <registry-url>/app:${{ github.sha }}-${{ matrix.arch }}
          docker-config: <path-to-config.json>

  manifest:
    needs: build
    runs-on: cw-static-pub-x64-4c
    steps:
      # This job must be logged in to the registry, e.g. with DOCKER_CONFIG pointing at a directory holding config.json.
      - run: |
          docker buildx imagetools create --tag <registry-url>/app:${{ github.sha }} \
            <registry-url>/app:${{ github.sha }}-amd64 \
            <registry-url>/app:${{ github.sha }}-arm64
```

### Emulated Builds on One Runner
To build several architectures in a single job, opt in to QEMU and pass the platforms through `buildx-args`.
Architectures other than the runner's are then built under emulation, which is much slower than a native build.

```yaml
- name: Build & Push Image (BuildKit)
  uses: coreweave/actions-public/build/buildx-build@main
  with:
    setup-qemu: "true"
    buildx-args: |
      --platform=linux/amd64,linux/arm64
```

## Build Cache
The builder is created fresh in every job, so it has no layers of its own to reuse. By default the action therefore
keeps a registry cache: it reads from and writes to the tag `buildcache-<architecture>` in the repository of the first
entry in `tags`, where `<architecture>` is the runner's (`amd64` or `arm64`). For `ghcr.io/acme/app:1.2.3` built on an
arm64 runner, that is `ghcr.io/acme/app:buildcache-arm64`.

- Each runner architecture has its own cache, so native per-architecture jobs do not overwrite each other. An emulated
  multi-arch build keeps all of its architectures in the one cache of the runner it runs on.
- Jobs on the same architecture that share a cache location replace each other's cache; the last one to finish wins.
- The credentials passed to the action must be allowed to push the cache. If the registry rejects it, the build still
  succeeds, without a cache for the next run.

> [!WARNING]
> The default `cache-mode: "max"` stores the layers of **every** build stage, including intermediate stages that never
> reach the pushed image. Anyone who can pull the cache can read them. If an intermediate stage holds something that
> must not be published, such as private sources, set `cache-mode: "min"` or point `cache-ref` at a private repository.
> Values passed with `--secret` are never cached in either mode.

### Changing the Cache
| To | Set |
|---|---|
| Cache only the layers of the pushed image | `cache-mode: "min"` |
| Store the cache somewhere else | `cache-ref: <registry-url>/app-cache` |
| Share one cache between several images built from the same Dockerfile | the same `cache-ref`, e.g. `<registry-url>/app-cache:backend`, on each |
| Build without a cache | `cache: "false"` |
| Take full control | `--cache-from` and `--cache-to` in `buildx-args`; the action then adds no cache flags of its own |

`cache-ref` is a repository with an optional tag. The action appends `-<architecture>` to the tag, and uses the tag
`buildcache` when there is none: `<registry-url>/app-cache:backend` becomes `<registry-url>/app-cache:backend-arm64` on
an arm64 runner.

Any other `buildx build` option goes through `buildx-args` unchanged:

```yaml
- uses: coreweave/actions-public/build/buildx-build@main
  with:
    cache-ref: <registry-url>/app-cache:backend
    buildx-args: |
      --target backend
      --build-arg=VERSION=1.2.3
      --secret id=netrc,src=${{ runner.temp }}/netrc
```

## Registry Rate Limits
Registries limit how many requests they accept per minute; GHCR, for example, allows 2000. A workflow that pushes many
images at once can exceed that, and the registry then rejects a push with HTTP 429 (`toomanyrequests`).

When a build fails that way, the action waits and runs it again, up to `rate-limit-retries` times (5 by default). The
wait grows with each attempt and is randomised, so jobs that were limited together do not all retry at the same
moment. The builder keeps the layers it already built, so a retry only repeats the push.

The same retry covers a connection that drops during the build, for example a download in a `RUN` step that ends
with `Connection reset by peer`, a TLS handshake timeout or an I/O timeout. Only the end of the build output, where
buildx reports the failure, is checked. Any other failure is not retried.

If a workflow still runs out of retries, lower how many builds run at once, for example with `strategy.max-parallel`
on the calling job.

## Docker Configuration
The action authenticates from its own temporary Docker config directory. It does not write to or remove the Docker
config the job already has, so a registry login made earlier in the job is still there afterwards. The build itself
uses only the credentials passed to this action.

## Authenticating to Multiple Container Registries

To authenticate to multiple container registries, you must create a Docker [`config.json`][docker-config-link] that has credentials for each container registry.

1. Generate a configuration file like the following template:

```yaml
build-and-push-image-with-docker-config:
  runs-on: ubuntu-latest
  steps:
    - name: Checkout repository
      uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1

    - name: Create Docker config
      run: |
          mkdir -p _tmp/buildkit/.docker
          cat > _tmp/buildkit/.docker/config.json <<EOF
          {
            "auths": {
              "https://<registry-url>": {
                "username": "${{ secrets.REGISTRY_USERNAME }}",
                "password": "${{ secrets.REGISTRY_PASSWORD }}"
              },
              "https://<registry-url2>": {
                "username": "${{ secrets.REGISTRY_USERNAME2 }}",
                "password": "${{ secrets.REGISTRY_PASSWORD2 }}"
              }
            }
          }
          EOF
```


2. Pass a path to this, relative to the root of your GitHub workspace.
```yaml
- name: BuildKit Build & Push
  uses: coreweave/actions-public/build/buildx-build@main
  with:
    docker-config: _tmp/buildkit/.docker/config.json
```

[buildx-link]: https://github.com/docker/buildx
[repo-secrets-link]: https://docs.github.com/en/actions/security-guides/using-secrets-in-github-actions
[docker-config-link]: https://docs.docker.com/engine/reference/commandline/cli/#configjson-properties
[`buildx build` options docs]: https://github.com/docker/buildx/blob/master/docs/reference/buildx_build.md#options
[secret-mounts-docs-link]: https://docs.docker.com/build/building/secrets/#secret-mounts
[imagetools-create-docs]: https://docs.docker.com/reference/cli/docker/buildx/imagetools/create/
