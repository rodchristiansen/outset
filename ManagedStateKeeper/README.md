# Managed State Keeper

A Prefs / Run / Logs window for outset, installed as
`/Applications/Utilities/Managed State Keeper.app`. Its one executable,
`Contents/MacOS/managedstatekeeper`, is also the outset engine every launchd
job runs and the privileged helper; the package installs no other engine and
no link to it, and puts `Contents/MacOS` on `PATH` through `/etc/paths.d/outset`.
The script folders under `/usr/local/outset` and the launchd job labels are
unchanged.

- **Prefs** edits `/Library/Preferences/io.macadmins.Outset.plist`. A key a
  configuration profile manages shows its managed value, gray and read-only;
  only the profile can change it. Other keys are editable, and **Save** asks
  for an administrator's name and password before anything is written.
- **Run** starts one of a fixed set of outset runs: login (privileged),
  on-demand (privileged), on-demand (user) and boot, and streams the output.
- **Logs** lists root runs from `/Library/Managed State/logs` and the signed-in
  user's runs (login-every, login-once, on-demand) from
  `~/Library/Logs/Managed State`, each under its own heading.

It ships inside the outset package, `Outset-<version>.pkg`, so every Mac that
gets outset gets the window too; there is no separate package.

The window never runs as root. Privileged runs and preference writes go through
`ManagedStateKeeperHelper`, which the outset postinstall installs as the LaunchDaemon
`io.macadmins.Outset.helper`. The helper accepts only a client signed as
`io.macadmins.Outset.gui` by its own Team ID, runs only the fixed outset
arguments for a named mode, writes only the keys the window edits and only
with an administrator's authorization (`system.privilege.admin`), and refuses
an outset binary that anyone but root could change. An unsigned build therefore
refuses every client: sign the helper and the app with the same Developer ID
before deployment.

Build and test:

```
swift test
```

```
make app
```

That builds the bundle under `build/pkg-root`; set `SIGNING_IDENTITY_APP` to sign
it. `packaging/buildReleasePackage.zsh` then builds the outset package with the
bundle inside, as the release workflow does:

```
packaging/buildReleasePackage.zsh 2026.01.31.0900 "build/pkg-root/Applications/Utilities/Managed State Keeper.app" artifacts
```

## Install layout

One app holds the one executable. The engine, the window and the privileged
helper are all the same file:

`/Applications/Utilities/Managed State Keeper.app/Contents/MacOS/managedstatekeeper`

| Path | Purpose |
|---|---|
| `/Applications/Utilities/Managed State Keeper.app` | The app, with its launchd job definitions in `Contents/Library` |
| `/etc/paths.d/outset` | One line, the app's `Contents/MacOS` folder, which puts the command on `PATH` |
| `/Library/LaunchDaemons/io.macadmins.Outset.*.plist`, `/Library/LaunchAgents/io.macadmins.Outset.*.plist` | The launchd jobs, each running the executable inside the app |
| `/usr/local/outset/` | The script folders (`boot-once`, `login-every`, `on-demand`, ...). The package installs nothing here |

There is no `/usr/local/outset/Outset.app`, no `/usr/local/outset/outset`
command and no link in `/usr/local/bin`. On upgrade the package removes the
command and the engine bundle that older builds installed, without running
anything in that bundle or following a link in its place, and leaves every
script folder and its contents as they are. It needs macOS 14 or later; the
preinstall refuses an older Mac before changing anything.

Logs are not migrated. Logs written before this version remain in
`/usr/local/outset/logs`, where the package leaves them untouched; new root
runs log to `/Library/Managed State/logs` and user runs to
`~/Library/Logs/Managed State`.

The command is `managedstatekeeper`. A script or launchd job calls it by its
full path; a shell started after the install finds it by name. With no options
it opens the window, and with any outset option it runs the engine:

```
"/Applications/Utilities/Managed State Keeper.app/Contents/MacOS/managedstatekeeper" --on-demand
```

## Packaging and upstream outset

Everything this package is built from lives in `packaging/`, so the files this
repository shares with upstream outset merge without conflict:

| Path | Purpose |
|---|---|
| `packaging/buildReleasePackage.zsh` | Builds `Outset-<version>.pkg` from the app bundle |
| `packaging/scripts/` | `preinstall`, `postinstall`, `managedstatekeeper-postinstall` and `outset-layout` |
| `packaging/launchd/` | The launchd job definitions, naming the executable inside the app |
| `packaging/upstream-ref` | Reads and checks `.agents/upstream.json`, and stamps the upstream tag into `Info.plist` as `UpstreamVersion` |
| `packaging/tests/` | `run_layout_test.zsh` checks the install layout against a temporary folder; `check_launchd_plists.zsh` checks the job definitions against upstream's; `check_upstream_ref.zsh` checks that a hostile upstream reference is refused |

Upstream's `Package/`, `Outset.xcodeproj`, `build_outset.zsh`, its integration
tests and its documentation stay as upstream has them. They still describe
`/usr/local/outset/Outset.app`; this repository's release neither builds nor
ships it. The job definitions in `packaging/launchd/` are copies of upstream's
`Package/Library` with three keys changed (`Program`, the first
`ProgramArguments` entry and `AssociatedBundleIdentifiers`);
`check_launchd_plists.zsh` fails when an upstream change to any other key has
not been carried over.
