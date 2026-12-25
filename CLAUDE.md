# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

`dockerize` is a small statically-compiled Go CLI (single `main` package at repo root, no
subpackages) that wraps a container's entrypoint command to: render config files from Go
`text/template` templates using env vars, tail log files to stdout/stderr, and wait for
dependent services (tcp/http/amqp/mysql/file/unix) before starting the wrapped process.

## Commands

```sh
mise install                   # installs the linters and formatters pinned in mise.lock
mise run ci                    # full CI check: formatting drift, tests with -race, all linters
mise run fmt                   # format Go, YAML, TOML and Markdown files
mise run lint                  # actionlint, hadolint, prettier, taplo, yamlfmt, golangci-lint
goreleaser release --snapshot --clean --skip=sign  # local dry-run of the full release (binaries, SBOMs, Docker images; needs syft and QEMU)
goreleaser check               # validate .goreleaser.yaml

go test ./...                  # run all tests directly
go test -run TestName ./...    # run a single test
go build .                     # build the dockerize binary
```

This is a fork of `powerman/dockerize`, whose `main` is merged in from time to time. Keep fork-only
changes small and out of files upstream owns where possible. Upstream's own release automation
(a release pull request created by `release.yml`) is deliberately absent: it needs secrets only
upstream has. `cliff.toml` and `CHANGELOG.md` belong to it and are kept as upstream ships them.

Go version is pinned in `go.mod` (single source of truth — CI's `setup-go` reads `go-version-file:
go.mod`, and there's no separate Docker build stage to keep in sync since release images are built
from prebuilt binaries, not compiled in-container).

Releases (tag pushes matching `v*`) are built by [GoReleaser](https://goreleaser.com)
(`.goreleaser.yaml`) via `.github/workflows/ci-cd.yml`: cross-compiles the 13 platform/arch
binaries, publishes them + a SLSA3 provenance attestation + cosign-signed checksums + SBOMs to the
GitHub Release, and builds three container image variants (`Dockerfile` = Alpine default,
`Dockerfile.chainguard` = hardened Chainguard `static` base, tagged with a `-chainguard` suffix, and
the same base with a FIPS 140-3 mode binary, tagged with a `-chainguard-fips` suffix)
pushed to both Docker Hub and GHCR, with SLSA3 image provenance attached to the GHCR copies via
`slsa-framework/slsa-github-generator`. `test.yml` runs on pull requests and main, and
`ci-cd.yml` calls it before a release. `grype.yml` scans the three images, freshly built on pull
requests and main and as published every day, and does not gate releases. The binary has no version set at link time: `-version` prints
the git tag that Go stamps into the build, so the release checkout must be clean and have its tags.
The path of `ci-cd.yml` is part of the cosign certificate identity of every release, so renaming it
breaks verification for users who pin that identity. Nothing is published outside of tagged
releases (GoReleaser's snapshot mode, the only way to build without a version tag, disables all
publishing).

## Architecture

Everything lives in flat files at the repo root, one concern per file:

- **main.go** — flag definitions (`init()`), a single `cfg` global struct holding all parsed
  options, and `main()`'s linear pipeline: validate flag combinations → load CA cert → load INI
  defaults into env → render templates → wait for URLs → start tailing → exec the wrapped command
  (or block with `select{}` if only tailing was requested, no command given).
- **flag.go** — custom `flag.Value` implementations (`stringsFlag`, `urlsFlag`, `httpHeadersFlag`,
  `statusCodesFlag`, `delimsFlag`) used to support repeatable/composite CLI flags.
- **wait.go** — `waitForURLs` fans out one goroutine per `-wait` URL (by scheme: file/tcp/tcp4/tcp6/
  unix/http/https/amqp/amqps/mysql), each retrying on `cfg.wait.delay` until ready or until the shared
  `context.WithTimeout` (`-timeout`) expires; results collected over a channel. URLs are logged with
  `Redacted()` because they may contain passwords.
- **template.go** — walks `-template src:dst` args (file or directory, recursive), rendering each
  with Go's `text/template` + Sprig funcs + custom funcs (`exists`, `parseUrl`, `isTrue`,
  `jsonQuery`, `readFile`). Preserves source file mode/uid/gid on the destination.
- **ini.go** — optional `-env` INI file (local path or http(s) URL) whose keys seed default env
  vars (`setDefaultEnv` in env.go only sets vars not already present in the environment).
- **tail.go** — wraps `github.com/powerman/tail` to follow a file and copy new content to
  stdout/stderr.
- **template_path.go** — splits `src:dst`, including Windows paths with a drive letter.
- **exec.go** — runs the wrapped command and forwards signals to it.
- **`os_*.go`** — platform-specific parts: signals, exit status, `-exec`, file ownership, and (Linux
  only, via `Pdeathsig`) killing the command if `dockerize` itself dies.
- **tls.go** — loads a custom CA cert (`-cacert`) into the system pool, shared by the `-wait`
  https/amqps and `-env` http(s) code paths.

Tests: `main_test.go` (flag/pipeline behavior) and `init_test.go` use `github.com/powerman/check`
and `github.com/powerman/gotest`; fixtures for template/env-injection scenarios live in `testdata/`
and `examples/`.

**Backward-compat note:** this fork's template functions (from Sprig) intentionally diverge from
upstream `jwilder/dockerize` — `default`, `contains`, `split`, `replace` behave differently and
`loop` was removed (use `untilStep`). See README's "Using Templates" section before changing
template function wiring.

## Conventions

- New CLI flags: add the `flag.Var`/`flag.XVar` call in `main.go`'s `init()`, wire validation into
  the `switch` in `main()` (pattern: one `case` per invalid combination, reporting via
  `fatalFlagValue`), and document it in the README's Command-line Options / Usage sections
  (required by `.github/CONTRIBUTING.md`).
- Linting is strict (`.golangci.yml` enables most golangci-lint linters); existing `//nolint`
  comments always include a reason — follow that pattern rather than blanket-disabling a linter.
- GitHub Actions are pinned to commit SHAs with the version in a trailing comment. The exception is
  `slsa-framework/slsa-github-generator`: slsa-verifier rejects provenance from a builder that is
  not referenced as `@vX.Y.Z`.
- The table of contents in `README.md` is maintained by hand; the one in `README.dockerhub.tmpl.md`
  is generated by `npx doctoc README.dockerhub.tmpl.md`.
