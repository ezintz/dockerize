# Contributing

Fixes, tests and better documentation are welcome. For a larger change, open an issue
first, so that you do not build something that does not fit the project.

1. Fork the repository and make the change on a branch.
2. Document changes that users notice in the README, and cover new code with tests.
3. Run the checks with `mise trust && mise install` once and `mise run` after that.
4. Open a pull request that says what changes and why, and how you tested it.

The title of a pull request follows [Conventional Commits](https://www.conventionalcommits.org),
for example `fix: close the file after an error`. CI checks this. Single commits may be named
as you like.

Your contribution is under the [license of the project](../LICENSE).

## Releasing

Only the maintainer releases. A release starts from a signed, annotated tag such as `v1.2.3`
(`git tag -s`) on a commit that is already on `main`. A tag made on GitHub's release page is not
signed, so CI refuses it. Delete a refused tag before creating it again.
