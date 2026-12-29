#!/usr/bin/env bash
# Points the "latest" tags to the images of a published release, unless a higher version is published
# or it is a release candidate.
# Usage: GH_TOKEN=... GITHUB_REPOSITORY=owner/name promote-images.sh TAG
set -euo pipefail

tag=$1 version=${1#v}
newest=$("$(dirname "$0")/newest.sh" "$tag")
if [ "$newest" != true ]; then
  echo "$tag is a candidate or a higher version is published, so \"latest\" stays."
  exit
fi

# The published file, because a tag in a registry can be moved and a repeated build gives other digests.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
gh release download "$tag" --repo "$GITHUB_REPOSITORY" --pattern digests.txt --dir "$work"
gh release verify-asset "$tag" "$work/digests.txt" --repo "$GITHUB_REPOSITORY"

while read -r digest name || [ -n "$digest" ]; do
  latest=${name%:*}:latest${name##*:"$version"}
  docker buildx imagetools create --tag "$latest" "${name%:*}@sha256:$digest"
  found=$(docker buildx imagetools inspect "$latest" --format '{{.Manifest.Digest}}')
  [ "$found" = "sha256:$digest" ] || {
    echo "::error::$latest is $found instead of sha256:$digest" >&2
    exit 1
  }
done <"$work/digests.txt"
