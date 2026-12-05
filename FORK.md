# This fork

`davidvornholt/lib-fints` publishes `@davidvornholt/lib-fints`: upstream's latest release of [lib-fints](https://github.com/robocode13/lib-fints) plus changes upstream hasn't released yet. Its one user is Kontor, David's private banking app, which needs SEPA credit transfers before upstream releases them. David decided this on 2026-12-05, on the condition that the fork never falls behind upstream.

It is a modified version of Robert Weber's lib-fints and keeps its license, LGPL-2.1-or-later, and its attribution. The published package carries a notice saying so at the top of its README and ships its source in `src`.

## Branches

- `main` mirrors upstream's `main` and nothing else. The fork build moves it.
- `dv`, the default branch, is what gets published: upstream's release tags and the branches below, joined with merge commits. Never squash or rebase into `dv`, because the build tells from the merge history what `dv` already contains, and the repository allows only merge commits for that reason.
- Each change the fork carries is a branch that could go upstream on its own: `feat/sepa-credit-transfer` (upstream pull request 50, whose head it is), `feat/tan-media` (`getTanMedia()`), and `fix/bank-reply-checks`. Start a new one from upstream's latest release tag, review it in a fork pull request against `main`, and merge it into `dv` through a pull request whose branch is `dv` with that merge.

## The fork build

[`.github/workflows/fork-build.yml`](.github/workflows/fork-build.yml) runs [`.github/fork/build.sh`](.github/fork/build.sh) daily and on every push to `dv`. It moves `main` to upstream's, merges upstream's latest npm release (its `v<version>` tag) and the latest state of `feat/sepa-credit-transfer` into `dv`, and runs the install, build and tests. It pushes the merges to `dv` only when all of that passes, and the run that push starts publishes the package.

A version keeps upstream's major and minor and counts the fork's builds in the patch: upstream 1.5.4 gives 1.5.401, 1.5.402 and so on, and upstream 1.5.5 continues at 1.5.501. Each version has a `dv-<version>` tag on the `dv` commit it was built from. A prerelease suffix such as `1.5.4-dv.1` would read better, but Dependabot neither groups prerelease updates nor classifies them as patch updates reliably, so Kontor's auto-merge might not land them. The build publishes when the package content (`src`, `package.json`, `tsconfig.json`, `LICENSE`) differs from the last tagged version, with npm trusted publishing and provenance. `package.json` in git stays upstream's, so that upstream's version bumps merge without conflicts. The build sets the fork's name and version only in the published copy.

Kontor pins an exact version, and Dependabot proposes each new one. Kontor's auto-merge lands it as a patch or minor update when Kontor's checks pass.

## When the build fails

A failed run opens an issue labelled `fork-build` that names what broke, or comments on the one that is open, and the next successful run closes it. Kontor stays on the last published version meanwhile.

- A merge conflict: in a branch from `dv`, merge the named ref (`git merge v<version>` after `git fetch --tags upstream`, or `git merge origin/feat/sepa-credit-transfer`), resolve the conflict, run `pnpm install && pnpm run build && pnpm run test -- --run`, and open a pull request into `dv`. Merging it starts the build, which publishes.
- Failing tests: fix them the same way, in the branch the failing change belongs to where possible, and merge that branch into `dv` again.
- `feat/sepa-credit-transfer` deleted or rebased: a rebased branch usually conflicts with `dv`'s earlier merge of it. Merge it by hand as above. When upstream pull request 50 is closed without a merge, ask David how the fork goes on.

## The end of the plan

Once an upstream release contains SEPA transfers, through upstream pull request 50 or the competing 51, the build opens an issue labelled `fork-plan-end`. Then:

1. Move Kontor back to the upstream package `lib-fints`. What upstream still lacks from `feat/tan-media` and `fix/bank-reply-checks` either goes upstream first or goes back into Kontor as a patch, as it was before the fork.
2. Stop the build with `gh workflow disable fork-build.yml`, deprecate the package with `npm deprecate @davidvornholt/lib-fints "Use lib-fints"`, and make `main` the default branch again.

If upstream merges pull request 51 instead of 50, its release conflicts with `dv`, and the build also opens a `fork-build` issue. Don't repair that one: end the plan instead.
