# dockerize

[![License MIT](https://img.shields.io/badge/license-MIT-royalblue.svg)](LICENSE)
[![Go version](https://img.shields.io/github/go-mod/go-version/ezintz/dockerize?color=blue)](https://go.dev/)
[![Test](https://img.shields.io/github/actions/workflow/status/ezintz/dockerize/test.yml?label=test)](https://github.com/ezintz/dockerize/actions/workflows/test.yml)
[![Release](https://img.shields.io/github/v/release/ezintz/dockerize?color=blue)](https://github.com/ezintz/dockerize/releases/latest)
[![Docker Pulls](https://img.shields.io/docker/pulls/ezintz/dockerize?color=blue&logo=docker&logoColor=white)](https://hub.docker.com/r/ezintz/dockerize/tags)
[![Sponsor](https://img.shields.io/badge/sponsor-ezintz-ea4aaa?logo=githubsponsors&logoColor=white)](https://github.com/sponsors/ezintz)

Utility to simplify running applications in docker containers.

Releases are signed and come with SLSA provenance and SBOMs. Besides the Alpine image there are
[Chainguard-based images](#chainguard-hardened-image) and
[FIPS 140-3 mode builds](#fips-140-3-mode-builds).

## Table of Contents

- [Overview](#overview)
- [Installation](#installation)
  - [Verifying releases](#verifying-releases)
  - [Docker Installation](#docker-installation)
  - [Chainguard hardened image](#chainguard-hardened-image)
  - [FIPS 140-3 mode builds](#fips-140-3-mode-builds)
  - [Go Install](#go-install)
- [Usage](#usage)
  - [Command-line Options](#command-line-options)
  - [Waiting for other dependencies](#waiting-for-other-dependencies)
  - [Timeout](#timeout)
  - [Delay before retrying](#delay-before-retrying)
  - [Use custom CA for SSL cert verification for https/amqps connections](#use-custom-ca-for-ssl-cert-verification-for-httpsamqps-connections)
  - [Skip SSL cert verification for https/amqps connections](#skip-ssl-cert-verification-for-httpsamqps-connections)
  - [Injecting env vars from INI file](#injecting-env-vars-from-ini-file)
  - [Customizing exit codes](#customizing-exit-codes)
- [Using Templates](#using-templates)
  - [jsonQuery](#jsonquery)
- [Sponsoring](#sponsoring)
- [Credits](#credits)
- [License](#license)

## Overview

dockerize is a utility to simplify running applications in docker containers.
It allows you to:

- generate application configuration files at container startup time
  from templates and container environment variables
- Tail multiple log files to stdout and/or stderr
- Wait for other services to be available using TCP, HTTP(S), unix
  before starting the main process.

The typical use case for dockerize is when you have an application
that has one or more configuration files
and you would like to control some of the values using environment variables.

For example, a Python application using Sqlalchemy
might not be able to use environment variables directly.
It may require that the database URL be read from a python settings file
with a variable named `SQLALCHEMY_DATABASE_URI`.
dockerize allows you to set an environment variable such as `DATABASE_URL`
and update the python file when the container starts.
In addition, it can also delay the starting of the python application
until the database container is running and listening on the TCP port.

Another use case is when the application logs to specific files on the filesystem
and not stdout or stderr.
This makes it difficult to troubleshoot the container using the `docker logs` command.
For example, nginx will log to `/var/log/nginx/access.log`
and `/var/log/nginx/error.log` by default.
While you can sometimes work around this,
it's tedious to find a solution for every application.
dockerize allows you to specify which logs files should be tailed
and where they should be sent.

See [A Simple Way To Dockerize Applications](http://jasonwilder.com/blog/2014/10/13/a-simple-way-to-dockerize-applications/)

## Installation

Dockerize available for these platforms:

| Platform      | Description                                  |
| ------------- | -------------------------------------------- |
| darwin-x86_64 | Intel macOS                                  |
| darwin-arm64  | Apple Silicon macOS                          |
| linux-x86_64  | 64-bit Linux                                 |
| linux-386     | 32-bit Linux                                 |
| linux-arm64   | 64-bit ARM Linux (aarch64)                   |
| linux-armel   | 32-bit ARMv5 Linux                           |
| linux-armhf   | 32-bit ARMv6 and ARMv7 Linux                 |
| linux-ppc64le | PowerPC 64-bit Linux                         |
| linux-s390x   | IBM Z Linux                                  |
| linux-mips64  | 64-bit little-endian MIPS Linux              |
| linux-riscv64 | 64-bit RISC-V Linux                          |
| windows-\*    | `x86_64.exe` and `arm64.exe`, not in v0.18.0 |

To download it with most base images all you need is to install `curl` first:

```sh
### alpine:
apk add curl

### debian, ubuntu:
apt update && apt install -y curl
```

and then install the latest version
(replace `linux-x86_64` with your platform from the table above):

```sh
curl -sfL https://github.com/ezintz/dockerize/releases/latest/download/dockerize-linux-x86_64 | install /dev/stdin /usr/local/bin/dockerize
```

or a specific version:

```sh
curl -sfL https://github.com/ezintz/dockerize/releases/download/v0.19.1/dockerize-linux-x86_64 | install /dev/stdin /usr/local/bin/dockerize
```

If `curl` is not available (e.g. busybox base image)
then you can use `wget`:

```sh
wget -O - https://github.com/ezintz/dockerize/releases/download/v0.19.1/dockerize-linux-x86_64 | install /dev/stdin /usr/local/bin/dockerize
```

### Verifying releases

Every release since v0.18.0 is built by [GoReleaser](https://goreleaser.com) in GitHub Actions and has:

- `checksums.txt`, which covers all binaries and SBOMs, with a keyless [cosign](https://docs.sigstore.dev) signature,
- an SBOM per binary (`*.sbom.json`; v0.18.0 has none), and
- signed provenance for the binaries and the container images, which says from which commit and by
  which workflow they were built. It meets [SLSA Build Level 3](https://slsa.dev/spec/v1.1/levels).

From v0.19.2-rc.1 on, the maintainer signs the Git tag, and the GitHub release is
[immutable](https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases):
nobody can change its files or move its Git tag. Image tags such as `latest` can still move, so pin
an image by digest if it must not change.

In the commands below, set the version that you downloaded. It is part of the check: without it, a
file from another version would pass too.

Verify a binary of v0.19.2-rc.1 or later with the [GitHub CLI](https://cli.github.com):

```sh
VERSION=0.19.2
gh attestation verify dockerize-linux-x86_64 --repo ezintz/dockerize \
  --signer-workflow ezintz/dockerize/.github/workflows/build.yml \
  --source-ref "refs/tags/v$VERSION" --deny-self-hosted-runners
```

Images work the same way, on Docker Hub and on GHCR. With `--bundle-from-oci` the provenance comes
from the registry instead of GitHub:

```sh
VERSION=0.19.2
gh attestation verify "oci://docker.io/ezintz/dockerize:$VERSION" --repo ezintz/dockerize \
  --signer-workflow ezintz/dockerize/.github/workflows/build.yml \
  --source-ref "refs/tags/v$VERSION" --deny-self-hosted-runners --bundle-from-oci
```

Or check the signature of `checksums.txt` and then the file against it, which works for every
release since v0.18.0:

```sh
VERSION=0.19.1
cosign verify-blob checksums.txt \
  --signature checksums.txt.sig --certificate checksums.txt.pem \
  --certificate-identity "https://github.com/ezintz/dockerize/.github/workflows/ci-cd.yml@refs/tags/v$VERSION" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com &&
  grep ' dockerize-linux-x86_64$' checksums.txt | sha256sum -c -
```

<details>
<summary>Provenance of v0.18.0 to v0.19.1</summary>

These releases were attested by the SLSA GitHub generator, and their images only on GHCR.
Verify a binary with [`slsa-verifier`](https://github.com/slsa-framework/slsa-verifier):

```sh
slsa-verifier verify-artifact dockerize-linux-x86_64 \
  --provenance-path multiple.intoto.jsonl \
  --source-uri github.com/ezintz/dockerize \
  --source-tag v0.19.1
```

and an image with cosign:

```sh
cosign verify-attestation --type slsaprovenance \
  --certificate-identity-regexp '^https://github\.com/slsa-framework/slsa-github-generator/\.github/workflows/generator_container_slsa3\.yml@refs/tags/v[0-9.]+$' \
  --certificate-github-workflow-repository ezintz/dockerize \
  --certificate-github-workflow-ref refs/tags/v0.19.1 \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  ghcr.io/ezintz/dockerize:0.19.1
```

</details>

### Docker Installation

If you need to support multiple platforms in your Dockerfile,
there are two recommended approaches:

1. Use `ezintz/dockerize` as base image -
   it's based on `alpine linux`,
   has dockerize pre-installed in `$PATH`,
   and available for all supported platforms:

   ```dockerfile
   FROM ezintz/dockerize:0.19.1
   ...
   ENTRYPOINT dockerize ...
   ```

2. Copy dockerize from the base image into your image
   using multi-stage build:

   ```dockerfile
   FROM ezintz/dockerize:0.19.1 AS dockerize
   FROM node:24-slim
   ...
   COPY --from=dockerize /usr/local/bin/dockerize /usr/local/bin/
   ...
   ENTRYPOINT ["dockerize", ...]
   ```

Both approaches will automatically use correct binary for your platform
without any manual platform detection.

The Alpine image contains the package updates that Alpine had published when the image was built.
Images released after v0.19.1 contain the licenses in `/usr/share/licenses/dockerize/`.

Images are published to both Docker Hub (`ezintz/dockerize`) and
[GHCR](https://ghcr.io) (`ghcr.io/ezintz/dockerize`), with the same digests.
See [Verifying releases](#verifying-releases) for their provenance.

Complete setups to start from, such as WordPress, an nginx load balancer and Kubernetes, are in [examples](examples/README.md).

### Chainguard hardened image

A hardened variant is published alongside the Alpine-based default, built on
[Chainguard](https://www.chainguard.dev/chainguard-images)'s distroless `static` base image
(`cgr.dev/chainguard/static`): no shell and no package manager. Each release pins the base image
by digest. It's tagged with a `-chainguard` suffix and published for
`linux/amd64` and `linux/arm64` (the only platforms Chainguard itself publishes `static` for):

```sh
docker pull ghcr.io/ezintz/dockerize:latest-chainguard
```

Because the base image has no shell or package manager, it isn't a suitable `FROM` base for
images that need to `RUN apk add ...` or `RUN sh -c ...` alongside `dockerize` -- use the
default Alpine-based image for that. It works well either as the final stage of your own image
(if your application's entrypoint doesn't need a shell either) or as a multi-stage `COPY`
source to grab just the `dockerize` binary onto another Chainguard base:

```Dockerfile
FROM ghcr.io/ezintz/dockerize:latest-chainguard AS dockerize
FROM cgr.dev/chainguard/static:latest
COPY --from=dockerize /usr/local/bin/dockerize /usr/local/bin/dockerize
...
ENTRYPOINT ["/usr/local/bin/dockerize"]
```

### FIPS 140-3 mode builds

Whether a Go program can be used in a FIPS 140-3 setting depends on the cryptographic module it
was _built_ with. The `-chainguard-fips` images contain a `dockerize` binary built with
`GOFIPS140=v1.26.0`. According to the
[Go FIPS 140-3 documentation](https://go.dev/doc/security/fips140), this:

- links the frozen Go Cryptographic Module v1.26.0, which is covered by
  [CMVP Certificate #5581](https://csrc.nist.gov/projects/cryptographic-module-validation-program/certificate/5581), and
- enables FIPS 140-3 mode by default, so TLS connections only negotiate FIPS 140-3 approved
  protocol versions, cipher suites, signature algorithms and key exchange mechanisms.

What this does **not** mean:

- The certificate covers the Go Cryptographic Module. Neither `dockerize` nor these images are
  FIPS-validated products.
- The certificate applies to the operating environments listed in the module's security policy.
  The base image used here, `cgr.dev/chainguard/static`, is not one of them. If you need a listed
  environment, build the binary yourself (see below) and run it on one.
- Using a validated module may not, on its own, satisfy your regulatory requirements.
- **v0.18.0 and its `latest-chainguard-fips` image are different:** they were built with
  `GOFIPS140=latest`, which enables FIPS 140-3 mode but links the Go toolchain's own copy of the
  crypto packages instead of a validated module version.

The images use the same freely pullable base as `-chainguard` and are published for `linux/amd64`
and `linux/arm64`:

```sh
docker pull ghcr.io/ezintz/dockerize:latest-chainguard-fips
```

Check which module version a binary contains with `go version -m`. `GOFIPS140=latest` in the
output means that no validated version is linked:

```sh
$ go version -m dockerize
...
	build	DefaultGODEBUG=fips140=on
	build	GOFIPS140=v1.26.0-cd900eea
```

To build it yourself, use Go 1.27.5 or later:

```sh
GOFIPS140=v1.26.0 CGO_ENABLED=0 go build -trimpath -ldflags "-s -w" -o dockerize .
```

### Go Install

If you have Go installed, you can install dockerize using `go install`:

```sh
go install github.com/ezintz/dockerize@latest
```

## Usage

dockerize works by wrapping the call to your application
using the `ENTRYPOINT` or `CMD` directives.

This would generate `/etc/nginx/nginx.conf` from the template located at `/etc/nginx/nginx.tmpl`
and send `/var/log/nginx/access.log` to `STDOUT`
and `/var/log/nginx/error.log` to `STDERR` after running `nginx`,
only after waiting for the `web` host to respond on `tcp 8000`:

```dockerfile
CMD dockerize \
  -template /etc/nginx/nginx.tmpl:/etc/nginx/nginx.conf \
  -stdout /var/log/nginx/access.log \
  -stderr /var/log/nginx/error.log \
  -wait tcp://web:8000 \
  nginx
```

### Command-line Options

You can specify multiple templates
by passing using `-template` multiple times:

```sh
dockerize -template template1.tmpl:file1.cfg -template template2.tmpl:file3
```

Templates can be generated to `STDOUT`
by not specifying a dest:

```sh
dockerize -template template1.tmpl
```

Template may also be a directory.
In this case all files within this directory are recursively processed as template
and stored with the same name in the destination directory.
If the destination directory is omitted,
the output is sent to `STDOUT`.
The files in the source directory are processed in sorted order
(as returned by `os.ReadDir`).

```sh
dockerize -template src_dir:dest_dir
```

If the destination file already exists,
dockerize will overwrite it.
The `-no-overwrite` flag overrides this behaviour.

```sh
dockerize -no-overwrite -template template1.tmpl:file
```

You can tail multiple files to `STDOUT` and `STDERR`
by passing the options multiple times.
(These options can't be combined with `-exec`.)

```sh
dockerize -stdout info.log -stdout perf.log
```

If your file uses `{{` and `}}` as part of it's syntax,
you can change the template escape characters using the `-delims`.

```sh
dockerize -delims "<%:%>" -template template1.tmpl
```

You can require all environment variables mentioned in template exists
with `-template-strict`:

```sh
dockerize -template-strict -template template1.tmpl
```

HTTP headers can be specified for http/https protocols.
If header is specified as a file path
then file must contain single string with `Header: value`.

```sh
dockerize -wait http://web:80 \
    -wait-http-header "Authorization:Basic QWxhZGRpbjpvcGVuIHNlc2FtZQ=="
```

Required HTTP status codes can be specified,
otherwise any 2xx status will be accepted.

```sh
dockerize -wait http://web:80 \
    -wait-http-status-code 302 \
    -wait-http-status-code 200
```

HTTP redirects can be ignored:

```sh
dockerize -wait http://web:80 -wait-http-skip-redirect
```

Dockerize process can be replaced with given command.
(This can't be combined with `-stdout`/`-stderr`.)

```sh
dockerize -exec some-command args...
```

### Waiting for other dependencies

It is common when using tools like [Docker Compose](https://docs.docker.com/compose/)
to depend on services in other linked containers,
however oftentimes relying on [links](https://docs.docker.com/compose/compose-file/#links) is not enough -
whilst the container itself may have _started_,
the _service(s)_ within it may not yet be ready -
resulting in shell script hacks to work around race conditions.

Dockerize gives you the ability to wait for services on a specified protocol
(`file`, `tcp`, `tcp4`, `tcp6`, `http`, `https`, `amqp`, `amqps`, `mysql` and `unix`)
before starting your application:

```sh
dockerize -wait tcp://db:5432 \
    -wait http://web:80 \
    -wait mysql://user:pass@db:3306/mydb \
    -wait file:///tmp/generated-file
```

Passwords in these URLs are masked in log messages.

Multiple URLs can also be specified with `-wait-list` flag,
that accept a space-separated list of URLs.
The behaviour is equivalent to use multiple `-wait` flags.
The two flags can be combined.

This command is equivalent to the one above:

```sh
dockerize -wait-list "tcp://db:5432 http://web:80 mysql://user:pass@db:3306/mydb file:///tmp/generated-file"
```

### Timeout

You can optionally specify how long to wait for the services to become available
by using the `-timeout #` argument (Default: 10 seconds).
If the timeout is reached and the service is still not available,
the process exits with status code 123.

```sh
dockerize -wait tcp://db:5432 \
    -wait http://web:80 \
    -timeout 10s
```

See [this issue](https://github.com/docker/compose/issues/374#issuecomment-126312313)
for a deeper discussion,
and why support isn't and won't be available in the Docker ecosystem itself.

### Delay before retrying

You can optionally specify how long to wait after a failed `-wait` check
by using the `-wait-retry-interval #` argument (Default: 1 second).

Waiting for 5 seconds before checking again
of a currently unavailable service:

```sh
dockerize -wait tcp://db:5432 -wait-retry-interval 5s
```

### Use custom CA for SSL cert verification for https/amqps connections

```sh
dockerize -cacert /path/to/ca.pem -wait https://web:80
```

### Skip SSL cert verification for https/amqps connections

```sh
dockerize -skip-tls-verify -wait https://web:80
```

### Injecting env vars from INI file

You can load defaults for missing env vars from INI file.
Multiline flag allows parsing multiline INI entries.
File with header must contain single string with `Header: value`.

```sh
dockerize -env /path/to/file.ini \
    -env-section SectionName \
    -multiline …
dockerize -env http://localhost:80/file.ini \
    -env-header "Header: value" \
    -env-header /path/to/file/with/header …
```

### Customizing exit codes

By default, dockerize exits with code 123 when encountering errors.
You can customize this using the `-exit-code` flag:

```sh
dockerize -exit-code 42 -wait tcp://db:5432 app
```

## Using Templates

Templates use Golang [text/template](http://golang.org/pkg/text/template/).
You can access environment variables within a template with `.Env`.

```gotmpl
{{ .Env.PATH }} is my path
```

In template you can use a lot of
[functions provided by Sprig](http://masterminds.github.io/sprig/)
plus a few built in functions as well:

- `exists $path` - Determines if a file path exists or not.
  `{{ if exists "/etc/default/myapp" }}`
- `parseUrl $url` - Parses a URL into it's
  [protocol, scheme, host, etc. parts](https://golang.org/pkg/net/url/#URL).
  Alias for [`url.Parse`](https://golang.org/pkg/net/url/#Parse)
  `{{ (parseUrl "https://example.com/path").Host }}`
- `isTrue $value` - Parses a string $value to a boolean value.
  `{{ if isTrue .Env.ENABLED }}`
- `jsonQuery $json $query` - Returns the result of a selection query
  against a json document.
- `readFile $fileName` - Returns the content of the named file
  or empty string if file not exists.
  `{{ readFile "/etc/hostname" }}`

**WARNING! Incompatibility with [original dockerize v0.6.1](https://github.com/jwilder/dockerize)!**
These template functions was changed because of adding Sprig functions,
so carefully review your templates before upgrading:

- `default` - order of params has changed.
- `contains` - now it works on string instead of map, use `hasKey` instead.
- `split` - now it split into map instead of list, use `splitList` instead.
- `replace` - order and amount of params has changed.
- `loop` - removed, use `untilStep` instead.

### jsonQuery

Objects and fields are accessed by name.
Array elements are accessed by index in square brackets (e.g. `[1]`).
Nested elements are separated by dots (`.`).

**Examples:**

With the following JSON in `.Env.SERVICES`

```json
{
  "services": [
    {
      "name": "service1",
      "port": 8000
    },
    {
      "name": "service2",
      "port": 9000
    }
  ]
}
```

the template expression `jsonQuery .Env.SERVICES "services.[1].port"`
returns `9000`.

## Sponsoring

If dockerize is useful to you, you can support its maintenance through
[GitHub Sponsors](https://github.com/sponsors/ezintz).
Sponsorships go to [@ezintz](https://github.com/ezintz), who maintains this repository,
and not to the authors named under [Credits](#credits).

## Credits

dockerize builds on the work of two projects, both under the MIT license:

- [jwilder/dockerize](https://github.com/jwilder/dockerize) by Jason Wilder is the original
  dockerize, started in 2014.
- [powerman/dockerize](https://github.com/powerman/dockerize) by Alex Efros has developed it
  further since 2018, among other things with the Sprig template functions and more `-wait` options.
  This repository contains its changes up to v0.25.5.

From version 0.25.5 down, [CHANGELOG.md](CHANGELOG.md) lists the changes of both under their own
version numbers, which are unrelated to the releases here.

Thanks to both, and to everyone who contributed to these projects.

## License

dockerize is licensed under the [MIT license](LICENSE).

Releases after v0.19.1 and their images also come with `THIRD_PARTY_NOTICES`,
the licenses of the Go modules compiled into the binary.
