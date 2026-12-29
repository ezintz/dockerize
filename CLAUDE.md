# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

`dockerize` is a small statically-compiled Go CLI (single `main` package at repo root, no
subpackages) that wraps a container's entrypoint command to: render config files from Go
`text/template` templates using env vars, tail log files to stdout/stderr, and wait for
dependent services (tcp/http/amqp/mysql/file/unix) before starting the wrapped process.

## Commands

```sh
mise trust && mise install     # once per checkout: tools pinned in mise.lock
mise run                       # format, test and lint; the everyday check
mise run ci                    # full CI check: formatting drift, tests with -race, all linters
mise run test                  # tests only: Go via gotestsum with -race, and the release scripts
mise run fmt                   # format Go, YAML, TOML and Markdown files
mise run lint                  # actionlint, hadolint, prettier, taplo, yamlfmt, golangci-lint, Windows test compile
mise run test:release          # tests of the scripts that sign and check release tags
mise run test:publish          # tests of the scripts that verify a release and move the latest tags
mise run fix                   # apply go fix and golangci-lint automatic fixes
goreleaser release --snapshot --clean  # local dry-run of the full release (binaries, SBOMs, Docker images; needs syft and QEMU)
goreleaser check               # validate .goreleaser.yaml

go test ./...                  # run all tests directly
go test -run TestName ./...    # run a single test
go build .                     # build the dockerize binary
```

`mise run ci` formats first and then requires `git status` to be empty, so it fails on any
uncommitted or untracked file. Commit before running it, or use plain `mise run`.

`TestWaitMySQL` is skipped unless `DOCKERIZE_TEST_MYSQL` holds the URL of a running server
(`mysql://...`). `GO_TEST_TIME_FACTOR` stretches test timings on a slow or emulated machine.

Pull request titles must be Conventional Commits (`type(scope): subject`); CI checks this.

The Go version is pinned twice, so bump both: `go.mod` (releases, govulncheck, and the native and
QEMU test jobs) and `mise.lock` (the `mise run ci` job). Release images copy prebuilt binaries, so no
Dockerfile holds a Go version.

Releases: Release Please (`release-please.yml`) keeps a pull request with the next version and the
changelog. After its merge the maintainer runs `scripts/sign-release`, and the signed tag starts
`ci-cd.yml`. That refuses any other tag, runs `test.yml`, and calls the reusable `build.yml`, where
[GoReleaser](https://goreleaser.com) (`.goreleaser.yaml`) builds 13 binaries with SBOMs into a draft
release and pushes three image variants to Docker Hub and GHCR: `Dockerfile` = Alpine default,
`Dockerfile.chainguard` = hardened Chainguard `static` base (`-chainguard`), and the same base with a
FIPS 140-3 mode binary (`-chainguard-fips`). Then the images are scanned, the images and all
files in checksums.txt are attested with `actions/attest`, checksums.txt is signed with cosign, and `scripts/verify-release.sh` checks it all.
Only then is the draft published, which makes it immutable, and `scripts/promote-images.sh` moves the
`latest` image tags. Keep these properties:

- A job that can sign or attest (`id-token: write`) runs no code of this project, and the job that
  builds cannot sign. SLSA Build Level 3 rests on this and on `build.yml` being a reusable workflow.
- People pin the paths of `ci-cd.yml` (cosign identity) and `build.yml` (`--signer-workflow`), so
  renaming either breaks verification.
- Everything that a repeated run does must be safe after publication: it verifies again and finishes
  what is missing, but never builds a published version again.
- A new binary or image variant also goes into the expected list in `scripts/verify-release.sh`, and the
  platforms of an image into the scan in `build.yml`.
- The repository variable `DOCKERHUB=off` leaves out Docker Hub, for a trial in another repository.

`test.yml` runs on pull requests and main, and `ci-cd.yml` calls it before a release. Besides `mise
run ci` it tests Linux arm64, Windows amd64/arm64 and, under QEMU, arm/v7, ppc64le, s390x and
riscv64. There is no macOS runner, so Darwin is only cross-compiled in CI. `grype.yml` scans the
three images, freshly built on pull requests and main and as published every day; releases are
scanned by `build.yml`. Its matrix mirrors `dockers_v2` in `.goreleaser.yaml`, and it pins the same
GoReleaser and Grype versions as `build.yml`. The binary has no version set at link time: `-version`
prints the git tag that Go stamps into the build, so the release checkout must be clean and have its
tags. Nothing is published outside of tagged releases (GoReleaser's snapshot mode, the only way to
build without a version tag, disables all publishing).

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
(`examples/` is user-facing sample material that no test reads). CLI tests run `main` in a subprocess via `testexec.Func`.

**Backward-compat note:** the template functions (from Sprig) intentionally diverge from
the original `jwilder/dockerize` — `default`, `contains`, `split`, `replace` behave differently and
`loop` was removed (use `untilStep`). See README's "Using Templates" section before changing
template function wiring.

## Conventions

- New CLI flags: add the `flag.Var`/`flag.XVar` call in `main.go`'s `init()`, wire validation into
  the `switch` in `main()` (pattern: one `case` per invalid combination, reporting via
  `fatalFlagValue`), and document it in the README's Command-line Options / Usage sections
  (required by `.github/CONTRIBUTING.md`).
- New `-wait` scheme: add the constant, validation `switch` case, `-wait` flag help and error
  message in `main.go`; the dispatch in `wait.go`; the expected strings in `main_test.go`; and the
  README.
- Linting is strict (`.golangci.yml` enables most golangci-lint linters); existing `//nolint`
  comments always include a reason — follow that pattern rather than blanket-disabling a linter.
- GitHub Actions are pinned to commit SHAs with the version in a trailing comment.
- The table of contents in `README.md` is maintained by hand; the one in `README.dockerhub.tmpl.md`
  is generated by `npx doctoc README.dockerhub.tmpl.md`.
