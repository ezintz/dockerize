#!/usr/bin/env bash
# Prints the number of the Release Please pull request whose merge made this commit. Refuses one that
# changes other files, because anybody who may push can add commits to its branch.
# Usage: GH_TOKEN=... GITHUB_REPOSITORY=owner/name release-pr.sh COMMIT
set -euo pipefail
export COMMIT=$1

for wait in 0 5 10 20; do # GitHub links a new commit to its pull request with a delay, and a request can fail.
  sleep "$wait"
  number=$(gh api "repos/$GITHUB_REPOSITORY/commits/$COMMIT/pulls" --jq '.[] | select(
      .merged_at != null and .merge_commit_sha == env.COMMIT and .base.ref == "main"
      and .head.ref == "release-please--branches--main" and .head.repo.full_name == env.GITHUB_REPOSITORY
      and .user.login == "github-actions[bot]").number') || number=
  if [ -n "$number" ]; then
    # Compared as JSON, because a file name can contain a line break. A renamed file is not "modified".
    expected=$(gh api "repos/$GITHUB_REPOSITORY/pulls/$number/files?per_page=100" --jq '(map([.status, .filename]) | sort)
      == [["modified", ".release-please-manifest.json"], ["modified", "CHANGELOG.md"]]')
    if [ "$expected" != true ]; then
      echo "::error::Pull request $number changes other files than the changelog and the version" >&2
      exit 1
    fi
    echo "$number"
    exit
  fi
done
echo "::error::$COMMIT is not the merge of a Release Please pull request" >&2
exit 1
