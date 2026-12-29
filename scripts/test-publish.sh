#!/usr/bin/env bash
# Tests newest.sh, verify-release.sh and promote-images.sh with stand-ins for gh, cosign and docker.
# Real signatures and attestations exist only on GitHub, so here the stand-ins check what is asked.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export STATE=$tmp/state GITHUB_REPOSITORY=example/app COMMIT=c0ffee
export IMAGES='ghcr.io/example/app docker.io/example/app'
mkdir "$tmp/bin"

cat >"$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  api\ *) cat "$STATE/published" ;; # fails if the file is missing
  "release download")
    if [ "${6-}" = --pattern ]; then cp "$STATE/release/$7" "$9/"; else cp "$STATE"/release/* .; fi ;;
  "release verify-asset") [ ! -e "$STATE/not-in-release" ] || { echo 'not in the release' && exit 1; } ;;
  "attestation verify")
    subject=$3
    case " $* " in
      *" --repo example/app --signer-workflow example/app/.github/workflows/build.yml --source-ref refs/tags/v1.2.3 --source-digest c0ffee --deny-self-hosted-runners "*) ;;
      *) exit 1 ;;
    esac
    [ "$4" != --bundle-from-oci ] || subject="$subject in registry"
    ! grep -qxF -- "$subject" "$STATE/unattested" ;;
  *) exit 1 ;;
esac
EOF
cat >"$tmp/bin/cosign" <<'EOF'
#!/bin/sh
[ ! -e "$STATE/badly-signed" ] || exit 1
case " $* " in
  *" --certificate-identity https://github.com/example/app/.github/workflows/ci-cd.yml@refs/tags/v1.2.3 --certificate-oidc-issuer https://token.actions.githubusercontent.com "*) ;;
  *) exit 1 ;;
esac
EOF
# Tags of the registries are files that contain a digest.
cat >"$tmp/bin/docker" <<'EOF'
#!/usr/bin/env bash
file() { echo "$STATE/tags/${1//\//_}"; }
case "$3" in
  inspect) cat "$(file "$4")" ;;
  create) echo "${6##*@}" >"$(file "$5")" ;;
esac
EOF
command -v sha256sum >/dev/null || printf '#!/bin/sh\nexec shasum -a 256 "$@"\n' >"$tmp/bin/sha256sum"
chmod +x "$tmp/bin/"*
export PATH=$tmp/bin:$PATH

fresh() {
  rm -rf "$STATE" "$tmp/empty"
  mkdir -p "$STATE/release" "$STATE/tags" "$tmp/empty"
  : >"$STATE/unattested"
  printf 'v1.2.2\nv0.9.10\n' >"$STATE/published"
  cd "$STATE/release"
  local platform variant image digest n=0
  for platform in darwin-arm64 darwin-x86_64 linux-{386,arm64,armel,armhf,mips64,ppc64le,riscv64,s390x,x86_64} \
    windows-{arm64,x86_64}.exe; do
    echo "$platform" >"dockerize-$platform"
    echo '{}' >"dockerize-$platform.sbom.json"
  done
  touch LICENSE THIRD_PARTY_NOTICES
  sha256sum -- * >"$tmp/sums"
  mv "$tmp/sums" checksums.txt
  touch checksums.txt.pem checksums.txt.sig
  for variant in '' -chainguard -chainguard-fips; do
    n=$((n + 1)) && digest=$(printf '%064d' "$n")
    for image in $IMAGES; do
      echo "$digest  $image:1.2.3$variant" >>digests.txt
      docker buildx imagetools create --tag "$image:1.2.3$variant" "$image@sha256:$digest"
    done
  done
  cd "$tmp/empty"
}

failed=0
result() {
  if [ "$1" = true ]; then echo "ok    $2"; else
    echo "FAIL  $2" && sed 's/^/      /' "$tmp/out"
    failed=1
  fi
}
accepts() {
  local name=$1 ok=true && shift
  "$@" >"$tmp/out" 2>&1 || ok=false
  result "$ok" "$name"
}
refuses() {
  local name=$1 message=$2 ok=true && shift 2
  if "$@" >"$tmp/out" 2>&1; then ok=false; fi
  grep -qF -- "$message" "$tmp/out" || ok=false
  result "$ok" "$name"
}
verify=("$here/verify-release.sh" v1.2.3)

fresh && accepts 'a complete release' "${verify[@]}"
# "publish" in ci-cd.yml makes this from GitHub's list of the files and compares the two.
listed=$(for file in "$STATE"/release/*; do echo "$(sha256sum <"$file" | cut -d' ' -f1)  ${file##*/}"; done |
  LC_ALL=C sort | sha256sum | cut -d' ' -f1)
result "$([ "$(tail -n 1 "$tmp/out")" = "$listed" ] && echo true)" 'its last line is the digest that "publish" expects'
scanned=$(jq -cRn '[inputs | capture("^(?<digest>[0-9a-f]{64})  (?<name>.+):(?<tag>[^:/]+)$")]' "$STATE/release/digests.txt")
SCANNED=$scanned accepts 'the images that were scanned' "${verify[@]}"
SCANNED=${scanned/0001/0009} refuses 'images of an earlier attempt' 'digests in digests.txt are not' "${verify[@]}"
fresh && rm "$STATE/release/dockerize-linux-386"
refuses 'a missing file' 'files of the release are not' "${verify[@]}"
fresh && touch "$STATE/release/extra"
refuses 'an extra file' 'files of the release are not' "${verify[@]}"
fresh && sed -i.bak /linux-386$/d "$STATE/release/checksums.txt" && rm "$STATE/release/checksums.txt.bak"
refuses 'a file without a checksum' 'files in checksums.txt are not' "${verify[@]}"
fresh && echo changed >"$STATE/release/dockerize-linux-386"
refuses 'a changed file' 'does not match checksums.txt' "${verify[@]}"
fresh && sed -i.bak '/docker.io.*fips$/d' "$STATE/release/digests.txt" && rm "$STATE/release/digests.txt.bak"
refuses 'a missing image' 'images in digests.txt are not' "${verify[@]}"
fresh && other=$(printf '%064d' 9)
sed -i.bak "/docker.io.*fips$/s/^[0-9]*/$other/" "$STATE/release/digests.txt" && rm "$STATE/release/digests.txt.bak"
docker buildx imagetools create --tag docker.io/example/app:1.2.3-chainguard-fips "x@sha256:$other"
refuses 'another image in one registry' 'registries have different images' "${verify[@]}"
fresh && touch "$STATE/badly-signed"
refuses 'a wrong signature' 'signature of checksums.txt is wrong' "${verify[@]}"
fresh && echo LICENSE >"$STATE/unattested"
refuses 'a file without attestation' 'No valid attestation: LICENSE' "${verify[@]}"
image=oci://docker.io/example/app@sha256:$(printf '%064d' 2)
fresh && echo "$image" >"$STATE/unattested"
refuses 'an image without attestation' "No valid attestation: $image" "${verify[@]}"
fresh && echo "$image in registry" >"$STATE/unattested"
refuses 'an attestation missing in the registry' "$image --bundle-from-oci" "${verify[@]}"
fresh && accepts 'the attestations of the right commit' "${verify[@]}"
fresh && COMMIT=other refuses 'attestations of another commit' 'No valid attestation' "${verify[@]}"
cut_line_end() {
  printf %s "$(cat "$STATE/release/digests.txt")" >"$tmp/cut" && mv "$tmp/cut" "$STATE/release/digests.txt"
}
fresh && image=docker.io/example/app:1.2.3-chainguard-fips && cut_line_end
docker buildx imagetools create --tag "$image" x@sha256:other
refuses 'a wrong last image without a line end' "$image is sha256:other" "${verify[@]}"
fresh && docker buildx imagetools create --tag ghcr.io/example/app:1.2.3 x@sha256:other
refuses 'an image tag that was moved' 'is sha256:other instead of' "${verify[@]}"

latest() { cat "$STATE/tags/$1_example_app:latest$2" 2>/dev/null || echo none; }
promote=("$here/promote-images.sh" v1.2.3)
fresh && echo v1.2.3 >>"$STATE/published" && cut_line_end
docker buildx imagetools create --tag ghcr.io/example/app:1.2.3 x@sha256:moved
accepts 'moving the latest tags' "${promote[@]}"
result "$([ "$(latest ghcr.io '') $(latest docker.io -chainguard-fips)" = \
  "sha256:$(printf '%064d' 1) sha256:$(printf '%064d' 3)" ] && echo true)" 'they point to the published digests'
result "$([ "$(find "$STATE/tags" -name '*:latest*' | wc -l)" -eq 6 ] && echo true)" 'all six were moved'
fresh && echo v1.2.3 >>"$STATE/published" && touch "$STATE/not-in-release"
refuses 'moving them to images that the release does not name' 'not in the release' "${promote[@]}"
result "$([ "$(latest ghcr.io '')" = none ] && echo true)" 'nothing was moved'
fresh && rm "$STATE/published"
refuses 'moving them while GitHub does not answer' 'No such file' "${promote[@]}"
result "$([ "$(latest ghcr.io '')" = none ] && echo true)" 'it moved nothing'
fresh && printf 'v1.2.3\nv1.2.10\n' >>"$STATE/published"
accepts 'an older version than the newest' "${promote[@]}"
result "$([ "$(latest ghcr.io '')" = none ] && echo true)" 'it moves nothing'

fresh && printf 'v1.2.3-rc.1\n' >>"$STATE/published"
accepts 'a release candidate' "$here/promote-images.sh" v1.2.3-rc.1
result "$([ "$(latest ghcr.io '')" = none ] && echo true)" 'it moves nothing either'
fresh && printf 'v1.2.3-rc.1\nv1.2.3\nv1.2.4-rc.1\n' >>"$STATE/published"
accepts 'a finished version next to candidates' "${promote[@]}"
result "$([ "$(latest ghcr.io '')" != none ] && echo true)" 'it moves the latest tags'
fresh && echo v1.2.3-rc.1 >"$STATE/published"
result "$([ "$("$here/newest.sh" v1.2.3-rc.1)" = false ] && echo true)" 'a candidate is not the newest without a finished version'

exit "$failed"
