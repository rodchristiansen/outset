---
name: upstream-sync
description: Update this fork of outset from upstream macadmins/outset. Use when pulling a new upstream release or feature into the fork, checking how far the fork is behind, resolving a conflict from an upstream merge, deciding whether an upstream change needs a matching change in Managed State Keeper, or cutting a fork release after a sync.
---

# Updating the fork from upstream outset

This repository is a fork of [macadmins/outset](https://github.com/macadmins/outset).
It tracks upstream closely and is meant to stay easy to update. This skill is
the whole procedure: what the fork changes, which files belong to whom, how to
merge a new upstream release, and how to release afterwards.

Two rules come before everything else.

1. Nothing is ever pushed to, or opened on, the upstream repository. No branch,
   tag, pull request or issue. The `upstream` remote is fetched from and
   nothing else. A change meant for upstream is a separate, deliberate piece
   of work by a person, not part of a sync.
2. Upstream's files are never deleted or rewritten to suit the fork. What the
   fork does not want, it does not build or ship. What the fork adds lives in
   paths upstream does not have.

## What the fork changes, and why

Upstream ships the engine as `/usr/local/outset/Outset.app` with a wrapper
command at `/usr/local/outset/outset`. The fork ships the same engine inside
one app with a window:

- One app: `/Applications/Utilities/Managed State Keeper.app`.
- One executable, in lower case: `Contents/MacOS/managedstatekeeper`. It is
  the outset engine every launchd job runs, the Prefs / Run / Logs window, and
  the privileged helper, chosen by its arguments.
- No symbolic links anywhere. The package does not install
  `/usr/local/outset/outset` or anything in `/usr/local/bin`.
- `PATH` comes from `/etc/paths.d/outset`, one line: the app's
  `Contents/MacOS` folder.
- Upstream's engine bundle is not built and not shipped. On upgrade the
  package removes the bundle and the command that older builds installed,
  without running anything in them or following a link in their place.
- The script folders under `/usr/local/outset`, the launchd job labels
  (`io.macadmins.Outset.*`), the preference domain (`io.macadmins.Outset`)
  and the package identifier are the same as upstream's, so a Mac can move
  between the two without losing its scripts, settings or run-once records.
- macOS 14 or later, because the window needs it.

The engine source in `Outset/` is upstream's, compiled into the app as a Swift
package library (`OutsetEngine`, defined by the root `Package.swift`) with the
compile flag `MANAGED_STATE_KEEPER`.

## Who owns which path

Fork-only paths. Upstream has none of these, so they never conflict:

| Path | What it is |
|---|---|
| `ManagedStateKeeper/` | The app: window, helper, tests, `Makefile` |
| `ManagedStateKeeper/packaging/` | Everything the package is built from: `buildReleasePackage.zsh`, `upstream-ref`, `scripts/`, `launchd/`, `tests/`, `resources/` |
| `Package.swift` (root) | Builds `Outset/` as the `OutsetEngine` library |
| `Outset/Utils/SessionLog.swift` | Per-run log sessions |
| `.github/workflows/release.yml`, `.github/workflows/managed-state-keeper.yml` | The fork's release and test workflows |
| `.agents/`, `.claude/`, `AGENTS.md` | This skill, `upstream.json`, agent instructions |

Upstream paths. Leave them as upstream has them:

| Path | Status in the fork |
|---|---|
| `Package/` (`Scripts/`, `Library/`, `outset`, `outset-pkg`, `outset-payload`, `generatePackage.zsh`) | Not built, not shipped. `packaging/` replaces it |
| `Outset.xcodeproj`, `build_outset.zsh`, `.github/workflows/build_outset_*_manual.yml` | Upstream's build of `Outset.app`. Not used by the fork's release |
| `IntegrationTests/`, `MDM/`, `README.md`, `legacy/`, `OutsetInstaller/` | Upstream's, describing upstream's layout |
| `Outset/`, `OutsetTests/` | Shared engine and its tests. The fork modifies some files; see the next section |

`ManagedStateKeeper/README.md` documents the fork's install layout. The root
`README.md` is upstream's and still describes `Outset.app`; that is expected.

## Upstream files the fork still modifies

These are the only places a merge can conflict. The current list comes from
the helper's `status` command; this section says what each change is for, so
a conflict can be resolved knowingly. The rule for every one: take upstream's
new behaviour, then put the fork's change back on top of it. Never drop an
upstream fix to make a conflict go away.

Engine embedding. The engine runs inside a long-lived helper process, so it
must return instead of ending the process, and a run must be stoppable.

- `Outset/Outset.swift`: `#if MANAGED_STATE_KEEPER` blocks add the public
  `OutsetEngine` entry points and remove `@main`; the run body is
  `runOutset()` and throws.
- `Outset/Utils/SystemUtils.swift`, `Outset/RunModes/*.swift`,
  `Outset/Utils/ItemProcessing.swift`: `ensureRoot`, `runIf`, `processItems`
  and the run-mode functions throw (`OutsetRunError`) where upstream calls
  `exit(1)`. A new upstream function that exits needs the same treatment.
- `Outset/Utils/FileUtils/Shell.swift`, `Outset/Utils/Network.swift`,
  `Outset/UserDefaults/Payloads.swift`, and the loops in
  `ItemProcessing.swift`, `Boot.swift`, `OnDemand.swift`: checks of
  `manualRun?.isCancelled` so the window's Stop button ends a run, and
  scripts started so that Stop reaches them.

Fixed preference domain. The app's bundle identifier is not the engine's, so
nothing may derive the domain from the bundle.

- `Outset/Globals.swift` defines `outsetPreferencesDomain` and
  `outsetDefaults`. `Checksum.swift`, `Payloads.swift`,
  `LegacyPreferences.swift` and `Preferences.swift` use them where upstream
  uses `Bundle.main.bundleIdentifier` or `UserDefaults.standard`. New upstream
  code that reads or writes preferences needs the same substitution.
- `Outset/Globals.swift` also reads the version from the app bundle, with the
  build number appended.

Managed preferences. `Outset/UserDefaults/Preferences.swift`: a configuration
profile's value wins over the local file in root runs, managed keys are not
copied into the local file, and an empty signing key counts as no key.

Logging. `Outset/Utils/Logging.swift` and `Outset/Globals.swift`: root runs
log under `/Library/Managed State/logs`, user runs under
`~/Library/Logs/Managed State`, in per-run session folders, with the folder
permissions checked. `Outset/RunModes/Boot.swift` no longer rotates the flat
log.

Hardening. `Outset/Utils/FileUtils/CoreFileUtils.swift` (payload permission
checks) and `Outset/Utils/ItemProcessing.swift` (separate run-once records
for background scripts).

Tests. `OutsetTests/*.swift` follow the changes above.
`OutsetTests/LoggingTests.swift` exists on both sides with different content;
keep the tests of both.

Project and build files.

- `Outset.xcodeproj/project.pbxproj`: adds `SessionLog.swift` and
  `LoggingTests.swift` to the targets and sets the deployment target to 12.0.
  On conflict take upstream's file and add those entries again.
- `.github/workflows/build_outset_*_manual.yml`, `build_outset.zsh`: runner,
  Xcode selection and `-arch arm64`. These workflows are not used by the
  fork; taking upstream's side is acceptable.
- `IntegrationTests/README.md`, `run_background_test.zsh`, `verify.zsh`: the
  log path only.
- `.gitignore`: one added line, `/.worktrees/`.
- `CHANGELOG.md`: fork entries under `Unreleased`. Keep both sides' entries.

Left over from before `packaging/` existed, and safe to take upstream's side
on: `Package/Scripts/postinstall`, `Package/Scripts/preinstall` and
`Package/outset`. The fork no longer ships them. If upstream changed them,
read the change and decide whether `packaging/scripts/` needs the same.

## The update procedure

Work in a worktree and on a build machine, not on a desktop someone is using:
the unit tests and the app build are heavy, and nothing here needs a screen.

See where the fork stands. This adds the `upstream` remote if it is missing,
disables pushing to it, fetches, and prints how far ahead and behind the fork
is, upstream's latest tag, which upstream tags may be pushed to the fork and
which may not, and the upstream files the fork modifies. The helper never
pushes anything itself.

It keeps upstream's tags in a namespace of their own, `refs/upstream-tags/`,
and never in `refs/tags`, and it names every ref in full
(`refs/remotes/origin/main`, `refs/remotes/upstream/main`). That way a tag or
branch upstream happens to call `main`, or a local tag with an upstream
release's name, cannot be mistaken for another ref. When you name an upstream
tag yourself, use the full form too, as the commands below do. Do not run
`git fetch upstream --tags`: it would copy upstream's tags into `refs/tags`.

```
.agents/skills/upstream-sync/sync status
```

Start the sync for the upstream release tag you want. This creates
`.worktrees/sync-upstream-<tag>` on the branch `sync/upstream-<tag>` from
`origin/main`, merges the tag without committing, and lists the conflicts.

```
.agents/skills/upstream-sync/sync start v4.3.0.22031
```

Move into the worktree it printed.

```
cd .worktrees/sync-upstream-v4.3.0.22031
```

Resolve each conflict using the previous section. To see what upstream
changed in a file since the last sync, compare the recorded commit with the
tag.

```
git diff "$(sed -n 's/.*"merge_base": *"\([^"]*\)".*/\1/p' .agents/upstream.json)" refs/upstream-tags/v4.3.0.22031 -- Outset/Utils/Logging.swift
```

Read what upstream changed outside the conflicts too, and apply the checklist
in the next section.

Update `.agents/upstream.json`: set `tag` to the merged tag, `commit` to the
full sha the tag points at, and `merge_base` to the same sha. Print the sha
with this.

```
git rev-parse 'refs/upstream-tags/v4.3.0.22031^{commit}'
```

The file is checked wherever it is read, because it travels with a merge and
its values end up in a build and in release notes. A tag may hold only
letters, digits, dots, underscores and hyphens, starts with a letter or
digit, and is at most 64 characters; the commit is a full lower-case sha; the
repository is `owner/name`. Anything else stops the build. Confirm the file
is valid, and that hostile values are refused, with these.

```
ManagedStateKeeper/packaging/upstream-ref check .agents/upstream.json
```

```
ManagedStateKeeper/packaging/tests/check_upstream_ref.zsh
```

Check the package sources. The first test runs the install layout against a
temporary folder and needs no root; the second fails if upstream changed a
launchd job definition that `packaging/launchd/` has not picked up.

```
ManagedStateKeeper/packaging/tests/run_layout_test.zsh
```

```
ManagedStateKeeper/packaging/tests/check_launchd_plists.zsh
```

Run the unit tests and build the app, from the `ManagedStateKeeper` folder.
The app icon needs Xcode 27 or later.

```
swift test
```

```
make app
```

Build the package and look at what it would install. Expect the app and
`./private/etc/paths.d/outset`, nothing under `./usr`, and no `Outset.app`.

```
packaging/buildReleasePackage.zsh 0000.00.00.0000 "build/pkg-root/Applications/Utilities/Managed State Keeper.app" /tmp/outset-sync-pkg
```

```
pkgutil --payload-files /tmp/outset-sync-pkg/Outset-0000.00.00.0000.pkg
```

Commit the merge, push the branch to `origin`, and open the pull request
against the fork's own `main`. Name the fork explicitly so the request cannot
land on upstream by default.

```
git push -u origin HEAD
```

```
gh pr create --repo <fork-owner>/outset --base main --title "Merge upstream outset v4.3.0.22031"
```

Merge it with a merge commit, not a squash: a squash drops upstream's commits
from the history, and the next sync then conflicts on everything again.

Upstream's release tags are kept in the fork as references, under two rules.

- An upstream tag reaches the fork only after the sync pull request that
  contains it has merged into the fork's `main`. A tag for upstream code that
  is not merged yet would make unreviewed code look approved, so it is not
  pushed.
- Tags are pushed to `origin` only. Nothing is pushed to `upstream`.

After the merge, run `status` again. It lists the upstream tags the fork
lacks in two groups: those already contained in `origin/main`, which may be
pushed, and those to leave alone ("not merged yet - do not push", or not an
upstream release tag at all, or a tag shaped like the fork's own
`vYYYY.MM.DD.HHMM` releases, which would start a release if it were pushed).

```
.agents/skills/upstream-sync/sync status
```

Push only tags from the first group, one by name, to `origin`, from the
upstream namespace to the fork's tags. Never push all tags at once.

```
git push origin refs/upstream-tags/v4.3.0.22031:refs/tags/v4.3.0.22031
```

An upstream tag does not start a fork release. The release workflow is
triggered only by the fork's own date-stamped names, and its first step stops
the run for any other name.

When the pull request is merged, remove the worktree and the branch.

## Does an upstream change need a change in the app?

Most engine changes need nothing: the app compiles `Outset/` directly, so a
fix or a new command-line option is in the next build. Check these.

- A new or renamed preference key. If an administrator should be able to edit
  it in the window, add it to `OutsetPreferenceKey` in
  `ManagedStateKeeper/Sources/ManagedStateKeeperXPC/HelperXPCProtocol.swift`
  and to the settings view and view model. The helper refuses any key not
  listed there.
- A new run mode. If it should be startable by hand, add it to `RunMode` in
  the same file and, for a root mode, to `OutsetEngine.PrivilegedMode` in
  `Outset/Outset.swift`.
- A new or changed launchd job in `Package/Library`. Copy the change into
  `ManagedStateKeeper/packaging/launchd/`, keeping the fork's three keys
  (`Program`, the first `ProgramArguments` entry,
  `AssociatedBundleIdentifiers`). `check_launchd_plists.zsh` fails until the
  two match. Add a new job's path to the lists in
  `packaging/scripts/postinstall`.
- A change to `Package/Scripts/preinstall` or `postinstall`. Decide whether
  `packaging/scripts/` needs the same behaviour, and port it there by hand.
- New code that calls `exit`, reads `Bundle.main.bundleIdentifier` or uses
  `UserDefaults.standard`. Convert it as described under "Upstream files the
  fork still modifies".
- A new source file in `Outset/`. Swift Package Manager picks it up; a file
  that is not Swift source must be added to `exclude` in the root
  `Package.swift`.
- A new package dependency or a higher minimum macOS. Update the root
  `Package.swift`.
- A new path, log location or file the engine writes. Check that the window's
  Logs tab and `ManagedStateKeeper/README.md` still describe it.
- Anything that assumes `/usr/local/outset/Outset.app` or the
  `/usr/local/outset/outset` command exists at runtime. The fork has neither.

## Versions and releases

Fork releases are versioned by date and time, `YYYY.MM.DD.HHMM`, never by
upstream's numbers. Take the stamp at the moment of release, in local time.

```
date +%Y.%m.%d.%H%M
```

A release is a tag `v<stamp>` on the fork's `main`, for example
`v2026.10.13.0103`; `pilot-v<stamp>` makes a pre-release. Pushing the tag to
`origin` runs `.github/workflows/release.yml`, which titles the release
`Outset <stamp>`. The app's `CFBundleShortVersionString` is the date part and
`CFBundleVersion` the time part.

Every release also names the upstream release it is based on, read from
`.agents/upstream.json`:

- the first line of the release notes is
  `Upstream: macadmins/outset <tag> (<short sha>)`;
- the app's `Info.plist` carries the same tag under `UpstreamVersion`.

So the file must be right before a release is cut; `sync status` says when it
disagrees with what `main` contains.

The release workflow stops, and publishes nothing, when any of these fail:

- the run was not started by a tag named `vYYYY.MM.DD.HHMM` or
  `pilot-vYYYY.MM.DD.HHMM` (checked first, before the checkout);
- the tagged commit is not on the fork's default branch, so a release is
  only ever built from merged code;
- `.agents/upstream.json` lacks a repository, a tag or a full commit sha, or
  any of them holds anything but the plain characters described above;
- a hostile tag, commit or repository is not refused, or an unmerged upstream
  tag can pass the helper's "merged" check through a ref of the same name
  (`check_upstream_ref.zsh`);
- a package script has a syntax error, the layout test fails, or a launchd
  job definition has drifted from upstream's;
- the built app's `UpstreamVersion` or date version is not what was asked;
- a bundled job definition does not run `Contents/MacOS/managedstatekeeper`;
- the app holds more than the one executable;
- the package payload lacks `./private/etc/paths.d/outset`, or that file is
  not the one expected line;
- the payload has anything under `./usr`, an `Outset.app`, or a symbolic link.

The package is published unsigned. Sign and notarize it with your own
Developer ID before deployment; the helper refuses every client until the app
is signed.
