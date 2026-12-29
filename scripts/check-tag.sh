#!/usr/bin/env bash
# Accepts a tag only if it is signed with the release key and made for exactly this name and commit.
# Usage: RELEASE_SIGNING_KEY='ssh-ed25519 AAAA...' check-tag.sh TAG COMMIT [REMOTE]
set -euo pipefail

fail() {
  echo "::error::$1" >&2
  exit 1
}

tag=$1 commit=$2 remote=${3:-origin}
[[ "$tag" =~ ^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-rc\.[1-9][0-9]*)?$ ]] || fail "$tag is not a version"
[[ "$commit" =~ ^[0-9a-f]{40}$ ]] || fail "$commit is not a full commit ID"
[[ "${RELEASE_SIGNING_KEY:-}" =~ ^ssh-ed25519\ [A-Za-z0-9+/=]+$ ]] || fail "RELEASE_SIGNING_KEY is not one ssh-ed25519 key"

ref=refs/checked/$tag
git fetch --quiet --no-tags --force "$remote" "refs/tags/$tag:$ref"
[ "$(git cat-file -t "$ref")" = tag ] || fail "$tag is not an annotated tag"

# The name inside the signature counts: a signed tag can be pushed again under another name.
header=$(git cat-file tag "$ref" | sed '/^$/q')
[ "$(sed -n 's/^tag //p' <<<"$header")" = "$tag" ] || fail "$tag was signed under another name"
[ "$(sed -n 's/^type //p' <<<"$header")" = commit ] || fail "$tag is not for a commit"
[ "$(sed -n 's/^object //p' <<<"$header")" = "$commit" ] || fail "$tag is not for commit $commit"

signers=$(mktemp)
trap 'rm -f "$signers"' EXIT
echo "release namespaces=\"git\" $RELEASE_SIGNING_KEY" >"$signers"
# Without the other two programs, only an SSH signature can be accepted.
git -c gpg.ssh.allowedSignersFile="$signers" -c gpg.openpgp.program=false -c gpg.x509.program=false \
  verify-tag "$ref" >/dev/null 2>&1 || fail "$tag is not signed with the release key"
echo "$tag is signed with the release key, for commit $commit"
