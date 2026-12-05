# This fork

`davidvornholt/lib-fints` publishes `@davidvornholt/lib-fints`: upstream's latest release of [lib-fints](https://github.com/robocode13/lib-fints) plus changes upstream hasn't released yet. Its one user is Kontor, David's private banking app, which needs SEPA credit transfers before upstream releases them (decided on 2026-12-05).

It is a modified version of Robert Weber's lib-fints and keeps its license, LGPL-2.1-or-later, and its attribution. The published package says so at the top of its README, marks each source file the fork added or changed with a dated first line, and ships its source in `src` with everything its build needs, so that it can be rebuilt from the package alone.

## Branches

- `main` mirrors upstream's `main` and nothing else. Bring it up to date with `gh repo sync davidvornholt/lib-fints -b main` when you need it; the fork build leaves it alone, so that upstream's workflow changes never start running here unreviewed.
- `dv`, the default branch, is what gets published: upstream's release tags and the branches below, joined with merge commits. Never squash or rebase into `dv`, because the build tells from the merge history what `dv` already contains, and the repository allows only merge commits for that reason.
- Each change the fork carries is a branch that could go upstream on its own: `feat/sepa-credit-transfer` (upstream pull request 50, whose head it is), `feat/tan-media` (`getTanMedia()`), and `fix/bank-reply-checks`. Start a new one from upstream's latest release tag, review it in a fork pull request against `main`, and merge it into `dv` through a pull request whose branch is `dv` with that merge.
- `dv` is the default branch, so a fresh clone checks it out. A change meant for upstream starts from `upstream/main` or an upstream release tag, never from `dv`: check with `git log upstream/main..<branch>` that it lists only that change before opening the upstream pull request.

## The fork build

[`.github/workflows/fork-build.yml`](.github/workflows/fork-build.yml) runs daily and on every push to `dv`. Its `prepare` job runs [`.github/fork/prepare.sh`](.github/fork/prepare.sh): it merges upstream's latest npm release (its `v<version>` tag) and the latest state of `feat/sepa-credit-transfer` into `dv` and runs the install, build and tests. When all of that passes, the `release` job pushes the merges to `dv`, and the run that push starts packs and publishes the package.

The `prepare` job runs upstream's code and holds no credentials. The `release` job holds them (the deploy key `FORK_DEPLOY_KEY`, which can push to protected paths such as workflows, and npm's trusted publishing) and runs no code that came from upstream: it repeats the merges itself from the same refs, with `dv`'s own scripts as they were before the merges ([`push-merges.sh`](.github/fork/push-merges.sh)), and pushes them only when they come to the tree the `prepare` job tested; or it checks the name, version, commit and settings of the package the `prepare` job packed and publishes it from outside the checkout. A merge that changes `.github/workflows`, `.github/actions` or `.github/fork` is never pushed on its own; the build fails and names it, and someone reviews and merges it by hand.

A version keeps upstream's major and minor and counts the fork's builds in the patch: upstream 1.5.4 gives 1.5.401, 1.5.402 and so on, upstream 1.5.5 continues at 1.5.501, and upstream 1.6.0 at 1.6.1. A prerelease suffix such as `1.5.4-dv.1` would read better, but Dependabot neither groups prerelease updates nor classifies them as patch updates reliably, so Kontor's auto-merge might not land them. npm is the record of what was published: each version names the commit it was built from in `gitHead`, the build publishes when the package content (`src`, the manifest, lockfile and build configuration, `LICENSE`, `README.md`, `FORK.md` and the packaging script) differs from that commit's, and the next version follows the highest one on npm. The `dv-<version>` tags only point at those commits. `package.json` in git stays upstream's, so that upstream's version bumps merge without conflicts; the build sets the fork's name and version, and the notices, only in the published copy, and checks that the packed package rebuilds from its own source.

Kontor pins an exact version, and Dependabot proposes the newest one weekly, after a cooldown of three days, so Kontor skips builds that a newer one replaced within the week. Kontor's auto-merge lands it as a patch or minor update when Kontor's checks pass. An upstream major release, such as 2.0.0 giving 2.0.1, is a major update, which David reviews by hand.

## When the build fails

A failed run opens an issue labelled `fork-build` that names what broke, or comments on the one that is open, and the next run that publishes or finds the package current closes it. Kontor stays on the last published version meanwhile.

- A merge conflict: in a branch from `dv`, merge the named ref (`git merge v<version>` after `git fetch --tags upstream`, or `git merge origin/feat/sepa-credit-transfer`), resolve the conflict, run `pnpm install && pnpm run build && pnpm run test -- --run`, and open a pull request into `dv`. Merging it starts the build, which publishes.
- A merge that changes workflows or the fork's scripts: read what the change runs and with which credentials, then merge it by hand the same way.
- Failing tests: fix them the same way, in the branch the failing change belongs to where possible, and merge that branch into `dv` again.
- `feat/sepa-credit-transfer` deleted or rebased: a rebased branch usually conflicts with `dv`'s earlier merge of it. Merge it by hand as above. When upstream pull request 50 is closed without a merge, ask David how the fork goes on.

## The end of the plan

Once an upstream release contains SEPA transfers, through upstream pull request 50 or the competing 51, the build opens an issue labelled `fork-plan-end`. Then:

1. Move Kontor back to the upstream package `lib-fints`. What upstream still lacks from `feat/tan-media` and `fix/bank-reply-checks` either goes upstream first or goes back into Kontor as a patch, as it was before the fork.
2. Stop the build with `gh workflow disable fork-build.yml`, deprecate the package with `npm deprecate @davidvornholt/lib-fints "Use lib-fints"`, and make `main` the default branch again.

If upstream merges pull request 51 instead of 50, its release conflicts with `dv`, and the build also opens a `fork-build` issue. Don't repair that one: end the plan instead.
