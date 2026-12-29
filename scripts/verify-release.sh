#!/usr/bin/env bash
# Checks a release before and after it is published: every file and image is there, unchanged, and attested by
# build.yml for this tag and commit. Prints a digest of all files to compare before publishing.
# Usage: IMAGES='ghcr.io/owner/name ...' COMMIT=... verify-release.sh TAG
# It runs in an empty directory and needs GH_TOKEN and GITHUB_REPOSITORY. SCANNED can hold the images of this
# build as JSON: an earlier attempt for the same tag has valid attestations too, but for other images.
set -euo pipefail

fail() {
  echo "::error::$1" >&2
  exit 1
}

tag=$1 version=${1#v}
platforms='darwin-arm64 darwin-x86_64 linux-386 linux-arm64 linux-armel linux-armhf linux-mips64
  linux-ppc64le linux-riscv64 linux-s390x linux-x86_64 windows-arm64.exe windows-x86_64.exe'
variants=('' -chainguard -chainguard-fips)

# Written out, because a list taken from the build would not show what the build left out.
built=$(
  for platform in $platforms; do printf '%s\n' "dockerize-$platform" "dockerize-$platform.sbom.json"; done
  printf '%s\n' LICENSE THIRD_PARTY_NOTICES
)
files=$(printf '%s\n' "$built" checksums.txt checksums.txt.pem checksums.txt.sig digests.txt)
: "${IMAGES:?}" "${COMMIT:?}"
images=$(for image in $IMAGES; do printf "$image:$version%s\n" "${variants[@]}"; done)

same() { # same WHAT EXPECTED ACTUAL
  diff <(sort <<<"$2") <(sort <<<"$3") >&2 || fail "The $1 are not the expected ones (< expected, > found)"
}

gh release download "$tag" --repo "$GITHUB_REPOSITORY"
same 'files of the release' "$files" "$(ls)"
same 'files in checksums.txt' "$built" "$(awk '{print $2}' checksums.txt)"
same 'images in digests.txt' "$images" "$(awk '{print $2}' digests.txt)"
if [ -n "${SCANNED-}" ]; then
  same 'digests in digests.txt' "$(jq -r '.[] | "\(.digest)  \(.name):\(.tag)"' <<<"$SCANNED")" "$(cat digests.txt)"
fi
# Only the images in one registry are scanned, so the others must be the same.
[ "$(awk '{sub(/.*:/, "", $2); print $2, $1}' digests.txt | sort -u | wc -l)" -eq "${#variants[@]}" ] ||
  fail 'The registries have different images'
sha256sum --check --strict --quiet checksums.txt >&2 || fail 'A file does not match checksums.txt'

cosign verify-blob checksums.txt --signature checksums.txt.sig --certificate checksums.txt.pem \
  --certificate-identity "https://github.com/$GITHUB_REPOSITORY/.github/workflows/ci-cd.yml@refs/tags/$tag" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com >&2 ||
  fail 'The signature of checksums.txt is wrong'

attested() {
  gh attestation verify "$@" --repo "$GITHUB_REPOSITORY" \
    --signer-workflow "$GITHUB_REPOSITORY/.github/workflows/build.yml" \
    --source-ref "refs/tags/$tag" --source-digest "$COMMIT" --deny-self-hosted-runners >/dev/null ||
    fail "No valid attestation: $*"
}
while read -r file; do attested "$file"; done <<<"$built"
while read -r digest name || [ -n "$digest" ]; do
  [[ "$digest" =~ ^[0-9a-f]{64}$ ]] || fail "$name has no digest"
  attested "oci://${name%:*}@sha256:$digest"
  attested "oci://${name%:*}@sha256:$digest" --bundle-from-oci
  found=$(docker buildx imagetools inspect "$name" --format '{{.Manifest.Digest}}')
  [ "$found" = "sha256:$digest" ] || fail "$name is $found instead of sha256:$digest"
done <digests.txt
echo "$tag is complete: $(wc -l <<<"$files") files and $(wc -l <<<"$images") images" >&2
sha256sum -- * | LC_ALL=C sort | sha256sum | cut -d' ' -f1
