#!/usr/bin/env bash
# Prints "true" if no release with a higher version than TAG is published, otherwise "false".
# A release candidate is never the newest, because "latest" is for finished versions.
# Usage: GH_TOKEN=... GITHUB_REPOSITORY=owner/name newest.sh TAG
set -euo pipefail

published=$(gh api --paginate "repos/$GITHUB_REPOSITORY/releases?per_page=100" --jq '.[] | select(.draft | not).tag_name')
highest=$(printf '%s\n' "$1" "$published" | sed -nE '/^v[0-9]+\.[0-9]+\.[0-9]+$/p' | sort -V | tail -n 1)
if [ "$highest" = "$1" ]; then echo true; else echo false; fi
