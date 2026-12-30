# Contributing

Fixes, tests and better documentation are welcome. For a larger change, open an issue
first, so that you do not build something that does not fit the project.

1. Fork the repository and make the change on a branch.
2. Document changes that users notice in the README, and cover new code with tests.
3. Run the checks with `mise trust && mise install` once and `mise run` after that.
4. Open a pull request that says what changes and why, and how you tested it.

Every commit message and the title of the pull request follow
[Conventional Commits](https://www.conventionalcommits.org), for example
`fix: close the file after an error`. The commits reach `main` one by one, and Release Please makes the next
version and the changelog from them. CI checks only the title.

Your contribution is under the [license of the project](../LICENSE).

## Releasing

Only the maintainer releases:

1. Release Please keeps a pull request with the next version and the changelog. Select
   "Approve workflows to run" there, because GitHub does not start checks for its own bot, and merge
   it with "Rebase and merge" when they pass.
2. Run `scripts/sign-release` from an up-to-date `main`. It shows the version and the commit, signs the tag with your SSH key
   and pushes it. A tag made in any other way is refused by CI, but never tag an old commit by hand: it
   would start the workflow of that commit, which may not check the signature.
3. The workflow "Release" builds, scans, attests and verifies everything and publishes it last. If it
   fails, repeat the failed jobs. A repeated run never builds a published version again. If the scan found a vulnerability or
   the files of the draft changed after the check, repeat all jobs, which builds everything again. For
   a vulnerability in a Go module or in the pinned Chainguard image, give up the version. After
   publication nothing is built again: if a published file or image is wrong, say so in the release
   notes and release the next version.

`scripts/sign-release` refuses until the repository is set up for this: immutable releases are on, a
rule lets only administrators create `v*` tags, another one forbids everybody to change or delete
them, and the variable `RELEASE_SIGNING_KEY` holds the public key, which is also a signing key of the
maintainer on GitHub. It also refuses when anything but `v*` tags can use the environment `release`, or
when a `DOCKERHUB_` secret exists in the repository itself. Without a waiting release it only checks this.

The environment `release`, which only `v*` tags can use, holds two access tokens for Docker Hub:

- `DOCKERHUB_ACCESS_TOKEN` with the scope "Read & Write" pushes the images.
- `DOCKERHUB_DESCRIPTION_TOKEN` with the scope "Read, Write, Delete" updates the description, which
  needs that scope. Only the job that does this gets it, so the build cannot delete images.

Neither may exist as a secret of the repository too, because a workflow on any branch could read it
there.

**Release candidates.** While `"prerelease"` is `true` in `release-please-config.json`, the proposed
versions are candidates such as `v1.2.3-rc.1`. They become pre-releases and never move the `latest`
tags. To finish a version, merge a pull request that sets it to `false`. If nothing was fixed since
the last candidate, its commit message also needs the line `Release-As: 1.2.3`, because Release
Please proposes nothing without a change. It ignores that line when ordinary text follows, so put it
last or into a block of its own:

```text
BEGIN_NESTED_COMMIT
chore: release 1.2.3

Release-As: 1.2.3
END_NESTED_COMMIT
```

**Giving up a version.** A pushed tag cannot be deleted or moved, so a version whose tag cannot be
released is skipped: cancel its run if one is still active and wait until it has stopped. Then
replace the label `autorelease: pending` of its merged pull request with `autorelease: tagged` and
merge the fix. The label also stops a repeated run from publishing it. Release Please then proposes
the next version. Delete the draft release if there is one.

If the version never got a tag, Release Please does not find where it ended and would count old commits
again. Then the fix also sets `"last-release-sha"` in `release-please-config.json` to the commit of the
merged release pull request. Remove it after the next release, because it overrides the normal search.
