<!-- START doctoc generated TOC please keep comment here to allow auto update -->
<!-- DON'T EDIT THIS SECTION, INSTEAD RE-RUN doctoc TO UPDATE -->

**Table of Contents**

- [dockerize](#dockerize)
  - [Quick start](#quick-start)
  - [Image variants](#image-variants)
  - [Core concepts](#core-concepts)
  - [Credits](#credits)
  - [Notable releases](#notable-releases)

<!-- END doctoc generated TOC please keep comment here to allow auto update -->

# dockerize

Utility to simplify running applications in docker containers: renders config file templates
from environment variables, tails log files to stdout/stderr, and waits for dependent services
(TCP/HTTP/AMQP/MySQL/file/unix) before starting your app's entrypoint. Also ships a hardened
[Chainguard](https://www.chainguard.dev/chainguard-images)-based image, including a build that
runs in Go's FIPS 140-3 mode (`-chainguard-fips`).

📖 **Full documentation for this version (`__TAG__`):**
https://github.com/ezintz/dockerize/blob/__TAG__/README.md

## Quick start

```Dockerfile
FROM ezintz/dockerize:__DOCKER_TAG__
...
ENTRYPOINT dockerize ...
```

## Image variants

| Tag suffix         | Base                        | Notes                                                                                                                                                                                                                                                                                                             |
| ------------------ | --------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| _(none)_           | Alpine                      | default; has a shell and package manager                                                                                                                                                                                                                                                                          |
| `-chainguard`      | `cgr.dev/chainguard/static` | hardened, no shell, `linux/amd64` + `linux/arm64` only                                                                                                                                                                                                                                                            |
| `-chainguard-fips` | `cgr.dev/chainguard/static` | same base; links Go Cryptographic Module v1.26.0 ([CMVP #5581](https://csrc.nist.gov/projects/cryptographic-module-validation-program/certificate/5581)) in FIPS 140-3 mode. The image itself is not FIPS-validated: [details](https://github.com/ezintz/dockerize/blob/__TAG__/README.md#fips-140-3-mode-builds) |

## Core concepts

- **Templates** -- render config files from Go `text/template` + Sprig funcs using container env vars
- **Tail** -- forward arbitrary log files to stdout/stderr so `docker logs` picks them up
- **Wait** -- block startup until dependent services (tcp/http/amqp/mysql/file/unix) are reachable

Also published to [GHCR](https://ghcr.io/ezintz/dockerize) and built from the
[GitHub repo](https://github.com/ezintz/dockerize). The images have signed provenance (SLSA Build
Level 3): [how to verify it](https://github.com/ezintz/dockerize/blob/__TAG__/README.md#verifying-releases).

## Credits

dockerize builds on [jwilder/dockerize](https://github.com/jwilder/dockerize) by Jason Wilder and
[powerman/dockerize](https://github.com/powerman/dockerize) by Alex Efros.

To support [@ezintz](https://github.com/ezintz), who maintains these images, see
[GitHub Sponsors](https://github.com/sponsors/ezintz).

## Notable releases

<!--
  Docker Hub has no per-version docs, so this is a manually curated list of
  releases that changed something worth knowing before you pick an image tag
  -- not every release. Add an entry here when a release changes what's in
  this description (new image variant, new verification method, etc).
-->

- **[v0.19.2](https://github.com/ezintz/dockerize/blob/v0.19.2/README.md)** -- provenance is made
  by GitHub's own attestations and is also stored on Docker Hub, and the files of a GitHub release
  cannot be changed after publication
- **[v0.18.0](https://github.com/ezintz/dockerize/blob/v0.18.0/README.md)** -- added the
  Chainguard hardened image and the `-chainguard-fips` build. In this version that build runs in
  FIPS 140-3 mode but does not link a validated module version. Also migrated releases to
  GoReleaser: SLSA3 provenance, cosign-signed checksums

Full history: [GitHub Releases](https://github.com/ezintz/dockerize/releases)
