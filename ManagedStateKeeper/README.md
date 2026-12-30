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
it. `Package/buildReleasePackage.zsh` then builds the outset package with the
bundle inside, as the release workflow does.
