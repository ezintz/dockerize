#!/usr/bin/env bash
# Tests check-tag.sh, release-pr.sh and sign-release with throwaway keys, a local repository in the
# place of GitHub, and a stand-in for gh that answers from files.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d)
eval "$(ssh-agent -s)" >/dev/null
trap 'ssh-agent -k >/dev/null; rm -rf "$tmp"' EXIT

export HOME=$tmp GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=$tmp/gitconfig ANSWERS=$tmp/answers
export GITHUB_REPOSITORY=example/app GIT_TERMINAL_PROMPT=0
unset XDG_CONFIG_HOME GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
cat >"$GIT_CONFIG_GLOBAL" <<EOF
[user]
  name = Test
  email = test@example.com
# sign-release must ignore this address.
[url "$tmp/elsewhere"]
  pushInsteadOf = https://github.com/example/app.git
EOF
for key in release other; do
  ssh-keygen -q -t ed25519 -N '' -C '' -f "$tmp/$key"
  ssh-add -q "$tmp/$key"
done
public() { cut -d' ' -f1,2 "$tmp/$1.pub"; }
RELEASE_SIGNING_KEY=$(public release)
export RELEASE_SIGNING_KEY

mkdir "$tmp/bin" "$ANSWERS"
cat >"$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
[ "${GH_HOST:-github.com}" = github.com ] || exit 1
case "$1 $2" in
  "variable get") echo "$RELEASE_SIGNING_KEY" ;;
  api\ *) jq -r "${4:-.}" "$ANSWERS/$(tr -c 'a-zA-Z0-9\n' _ <<<"$2")" ;;
  *) exit 1 ;;
esac
EOF
# Leads the address on GitHub to the local repository.
cat >"$tmp/bin/git" <<EOF
#!/bin/sh
exec "$(command -v git)" -c "url.$tmp/server.insteadOf=https://github.com/example/app.git" "\$@"
EOF
# The retries of release-pr.sh wait half a minute.
printf '#!/bin/sh\n' >"$tmp/bin/sleep"
chmod +x "$tmp/bin/"*
export PATH=$tmp/bin:$PATH
answer() { cat >"$ANSWERS/$(tr -c 'a-zA-Z0-9\n' _ <<<"$1")"; }

git init -q --bare -b main "$tmp/server"
git clone -q "$tmp/server" "$tmp/work" 2>/dev/null
cd "$tmp/work"
echo '{".": "1.2.3"}' >.release-please-manifest.json
git add . && git commit -qm 'chore(main): release 1.2.3'
commit=$(git rev-parse HEAD)
git commit -q --allow-empty -m 'fix: a later change'
later=$(git rev-parse HEAD)
git push -q origin HEAD:main

failed=0
result() {
  if [ "$1" = true ]; then echo "ok    $2"; else
    echo "FAIL  $2" && sed 's/^/      /' "$tmp/out"
    failed=1
  fi
}
accepts() {
  local name=$1 ok=true && shift
  "$@" >"$tmp/out" 2>&1 </dev/null || ok=false
  result "$ok" "$name"
}
# The message is compared too, because a case refused for another reason tests nothing.
refuses() {
  local name=$1 message=$2 ok=true && shift 2
  if "$@" >"$tmp/out" 2>&1 </dev/null; then ok=false; fi
  grep -qF -- "$message" "$tmp/out" || ok=false
  result "$ok" "$name"
}
on_server() { git ls-remote --tags "$tmp/server" 'v*'; }
# make_tag KEY NAME COMMIT
make_tag() {
  git -c gpg.format=ssh -c "user.signingKey=key::$(public "$1")" tag -f -s -m "$2" "$2" "$3" >/dev/null
  git push -qf origin "refs/tags/$2"
}
check=$here/check-tag.sh

make_tag release v1.2.3 "$commit"
accepts 'a tag signed with the release key' "$check" v1.2.3 "$commit"
refuses 'a tag of another commit' 'is not for commit' "$check" v1.2.3 "$later"
refuses 'a missing key' 'is not one ssh-ed25519 key' env RELEASE_SIGNING_KEY= "$check" v1.2.3 "$commit"
refuses 'a tag that does not exist' "couldn't find remote ref" "$check" v9.9.9 "$commit"
refuses 'a name that is no version' 'is not a version' "$check" v1.2.3-beta.1 "$commit"
make_tag release v1.2.3-rc.1 "$commit"
accepts 'a release candidate' "$check" v1.2.3-rc.1 "$commit"
git push -q origin refs/tags/v1.2.3:refs/tags/v1.2.4
refuses 'a signed tag under another name' 'signed under another name' "$check" v1.2.4 "$commit"
make_tag other v1.2.5 "$commit"
refuses 'a tag signed with another key' 'not signed with the release key' "$check" v1.2.5 "$commit"
git tag -a -m v1.2.6 v1.2.6 "$commit" && git push -q origin v1.2.6
refuses 'an unsigned tag' 'not signed with the release key' "$check" v1.2.6 "$commit"
git tag v1.2.7 "$commit" && git push -q origin v1.2.7
refuses 'a tag without a message' 'not an annotated tag' "$check" v1.2.7 "$commit"
{ git cat-file tag v1.2.3 | sed 's/^tag v1.2.3$/tag v1.2.8/'; } | git hash-object -t tag -w --stdin >"$tmp/forged"
git push -q origin "$(cat "$tmp/forged"):refs/tags/v1.2.8"
refuses 'a tag changed after it was signed' 'not signed with the release key' "$check" v1.2.8 "$commit"

pull() { # pull AUTHOR HEAD LABEL
  jq -n --arg commit "$commit" --arg author "$1" --arg head "$2" --arg label "$3" '[{number: 7,
    merged_at: "2000-01-01", merge_commit_sha: $commit, base: {ref: "main"}, user: {login: $author},
    head: {ref: $head, repo: {full_name: "example/app"}}, labels: [{name: $label}]}]'
}
files() { jq -n '[$ARGS.positional[] | {filename: ., status: "modified"}]' --args "$@" | answer 'repos/example/app/pulls/7/files?per_page=100'; }
files CHANGELOG.md .release-please-manifest.json
bot='github-actions[bot]' branch=release-please--branches--main
pull "$bot" "$branch" x | answer "repos/example/app/commits/$commit/pulls"
accepts 'the merge of a release pull request' "$here/release-pr.sh" "$commit"
files CHANGELOG.md .release-please-manifest.json main.go
refuses 'a release pull request that changes the program' 'changes other files' "$here/release-pr.sh" "$commit"
files $'CHANGELOG.md\n' .release-please-manifest.json
refuses 'a file name that ends with a line break' 'changes other files' "$here/release-pr.sh" "$commit"
jq -n '[{filename: "CHANGELOG.md", status: "renamed"}, {filename: ".release-please-manifest.json", status: "modified"}]' |
  answer 'repos/example/app/pulls/7/files?per_page=100'
refuses 'another file renamed to the changelog' 'changes other files' "$here/release-pr.sh" "$commit"
pull somebody "$branch" x | answer "repos/example/app/commits/$commit/pulls"
refuses "somebody else's pull request" 'is not the merge' "$here/release-pr.sh" "$commit"
pull "$bot" feature x | answer "repos/example/app/commits/$commit/pulls"
refuses 'the merge of another pull request' 'is not the merge' "$here/release-pr.sh" "$commit"
pull "$bot" "$branch" x | answer "repos/example/app/commits/$later/pulls"
refuses 'a commit after the merge' 'is not the merge' "$here/release-pr.sh" "$later"

rm "${ANSWERS:?}"/*
refuses 'a commit GitHub gives no answer for' 'is not the merge' "$here/release-pr.sh" "$commit"

git push -q origin --delete v1.2.3 v1.2.3-rc.1 v1.2.4 v1.2.5 v1.2.6 v1.2.7 v1.2.8
answer repos/Example/App <<<'{"full_name": "example/app"}'
git init -q --bare "$tmp/elsewhere"
# Another spelling of the name and somebody else's repository in the environment must not matter.
sign=(env GH_HOST=ghe.example.com GIT_DIR="$tmp/elsewhere"
  GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0="url.$tmp/elsewhere.pushInsteadOf"
  GIT_CONFIG_VALUE_0=https://github.com/example/app.git
  GIT_CONFIG_PARAMETERS="'url.$tmp/elsewhere.pushInsteadOf'='https://github.com/example/app.git'" "$here/sign-release" Example/App)
# shellcheck disable=SC2329 # called through accepts and refuses
yes_to() { "$@" <<<y; }
closed="repos/example/app/pulls?state=closed&base=main&head=example:$branch&per_page=100"
admins='[{"actor_type": "RepositoryRole", "actor_id": 5}]'
settings() { # settings IMMUTABLE WHO_MAY_CREATE WHO_MAY_CHANGE RULES...
  local immutable=$1 create=$2 change=$3 && shift 3
  answer repos/example/app/immutable-releases <<<"{\"enabled\": $immutable}"
  answer 'repos/example/app/rulesets?per_page=100' <<<'[
    {"id": 1, "target": "tag", "enforcement": "active"}, {"id": 2, "target": "tag", "enforcement": "active"}]'
  ruleset "$create" creation | answer repos/example/app/rulesets/1
  ruleset "$change" "$@" | answer repos/example/app/rulesets/2
}
ruleset() { # ruleset WHO_MAY_BYPASS RULES...
  local bypass=$1 && shift
  jq -n --argjson bypass "$bypass" '{conditions: {ref_name: {include: ["refs/tags/v*"], exclude: []}},
    rules: [$ARGS.positional[] | {type: .}]} + if $bypass then {bypass_actors: $bypass} else {} end' --args "$@"
}
jq -n --arg key "$RELEASE_SIGNING_KEY" '[{key: $key}]' | answer 'users/example/ssh_signing_keys?per_page=100'
answer user <<<'{"id": 1, "login": "example", "name": "Example"}'

environment() { answer repos/example/app/environments/release <<<"{\"deployment_branch_policy\": $1}"; }
custom='{"protected_branches": false, "custom_branch_policies": true}'
policies() { answer 'repos/example/app/environments/release/deployment-branch-policies?per_page=100' <<<"{\"branch_policies\": [$1]}"; }
tags='{"name": "v*", "type": "tag"}'
secrets() { answer 'repos/example/app/actions/secrets?per_page=100' <<<"{\"secrets\": [$1]}"; }
environment "$custom" && policies "$tags" && secrets ''

settings true "$admins" '[]' update deletion
answer "$closed" <<<'[]'
accepts 'nothing waits for a tag' "${sign[@]}"
settings false "$admins" '[]' update deletion
refuses 'wrong settings while nothing waits' 'Immutable releases are off' "${sign[@]}"
pull "$bot" "$branch" 'autorelease: pending' | answer "$closed"
pull "$bot" "$branch" 'autorelease: pending' | answer "repos/example/app/commits/$commit/pulls"
files CHANGELOG.md .release-please-manifest.json main.go
settings true "$admins" '[]' update deletion
refuses 'signing a release pull request that changes the program' 'changes other files' yes_to "${sign[@]}"
files CHANGELOG.md .release-please-manifest.json
settings false "$admins" '[]' update deletion
refuses 'signing while immutable releases are off' 'Immutable releases are off' yes_to "${sign[@]}"
settings true "$admins" '[]' update
refuses 'signing while tags can be deleted' 'forbids everyone the deletion' yes_to "${sign[@]}"
settings true "$admins" "$admins" update deletion
refuses 'signing while somebody may move tags' 'forbids everyone the update' yes_to "${sign[@]}"
settings true "$admins" null update deletion
refuses 'signing while the exceptions are unknown' 'forbids everyone the update' yes_to "${sign[@]}"
settings true '[]' '[]' update deletion
refuses 'signing while nobody may create tags' 'only administrators create' yes_to "${sign[@]}"
settings true "$admins" '[]' update deletion
open='is not limited to v* tags'
environment null
refuses 'signing while every branch can use the environment' "$open" yes_to "${sign[@]}"
environment '{"protected_branches": true, "custom_branch_policies": false}'
refuses 'signing while protected branches can use the environment' "$open" yes_to "${sign[@]}"
environment "$custom" && policies "$tags, {\"name\": \"main\", \"type\": \"branch\"}"
refuses 'signing while a branch can use the environment too' "$open" yes_to "${sign[@]}"
policies '{"name": "v*", "type": "branch"}'
refuses 'signing while branches named v* can use the environment' "$open" yes_to "${sign[@]}"
policies "$tags" && secrets '{"name": "DOCKERHUB_ACCESS_TOKEN"}'
refuses 'signing while the repository has the token too' 'DOCKERHUB_ACCESS_TOKEN is a secret of the repository' yes_to "${sign[@]}"
rm "$ANSWERS"/*actions_secrets*
refuses 'signing while the secrets are unknown' 'Could not open' yes_to "${sign[@]}"
secrets ''
answer 'users/example/ssh_signing_keys?per_page=100' <<<'[]'
refuses 'signing with a key GitHub does not know' 'not a signing key of example' yes_to "${sign[@]}"
jq -n --arg key "$RELEASE_SIGNING_KEY" '[{key: $key}]' | answer 'users/example/ssh_signing_keys?per_page=100'
refuses 'signing without a yes' 'Nothing was signed' "${sign[@]}"
result "$([ -z "$(on_server)" ] && echo true)" 'no tag was pushed so far'
accepts 'signing after a yes' yes_to "${sign[@]}"
accepts 'the pushed tag' "$check" v1.2.3 "$commit"
before=$(on_server)
accepts 'signing a second time' "${sign[@]}"
result "$([ "$(on_server)" = "$before" ] && echo true)" 'the second time changed nothing'
git push -q origin --delete v1.2.3 && make_tag other v1.2.3 "$commit"
refuses 'signing over a wrong tag' 'not signed with the release key' yes_to "${sign[@]}"

exit "$failed"
