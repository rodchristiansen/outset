# outset (fork)

This is a fork of [macadmins/outset](https://github.com/macadmins/outset). It
ships the outset engine inside one app, `/Applications/Utilities/Managed State
Keeper.app`, whose single executable `managedstatekeeper` is the engine, a
Prefs / Run / Logs window and the privileged helper. It installs no symbolic
links and no `/usr/local/outset/Outset.app`; `PATH` comes from
`/etc/paths.d/outset`.

## Staying close to upstream

The fork must stay easy to update from upstream. Fork work goes in fork-only
paths (`ManagedStateKeeper/`, `.agents/`, the fork's two workflows). Files that
exist upstream are not deleted or rewritten; what the fork does not want, it
does not build or ship. Nothing is ever pushed to or opened on the upstream
repository.

To update from upstream, resolve a sync conflict, or cut a release, follow the
`upstream-sync` skill: `.agents/skills/upstream-sync/SKILL.md`. The upstream
release the fork is based on is recorded in `.agents/upstream.json`.

## Versions

Releases are date stamps, `YYYY.MM.DD.HHMM`, tagged `v<stamp>`. Upstream's own
tags are kept as references and never trigger a release.

## Worktrees

Create development worktrees inside this repository at `./.worktrees/<name>`,
never as sibling folders. `/.worktrees/` is listed in `.gitignore`.

## Builds and tests

Run `swift test`, `make app` and the package build on a build machine, not on
a desktop someone is using. The checks that need no build are
`ManagedStateKeeper/packaging/tests/run_layout_test.zsh` and
`ManagedStateKeeper/packaging/tests/check_launchd_plists.zsh`.
