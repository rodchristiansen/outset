# Changelog
All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed

- **Privileged login run-once records**: use a per-user record for privileged login scripts and packages while keeping boot records machine-wide.

- **Signing-key persistence**: represent an unset signing key as an empty string so boot-time preference writes contain valid property-list values.

- **Background script timeout**: align with upstream's 30-second default; set `background_script_timeout` to `0` to disable the limit. Preferences now store a concrete integer instead of an optional value.

- **DMG-delivered packages were never installed** (`DMG.swift`, `Packages.swift`): `mountDmg` returned the entire multi-line output of `hdiutil attach` (device nodes and content hints) as if it were the mount point, so the DMG's contents were never found and no packages inside it were installed. This persisted after the 4.3.0 DMG fix. The image is now attached with `-plist` and the mount point is read from the `system-entities` array. If an image cannot be mounted, the item is logged and skipped instead of being processed with an invalid path. Image and package paths are now passed as arguments rather than interpolated into the command string, so paths containing spaces work.

- **`wait_for_network` parsing**: adopt upstream's strict boolean parser and regression tests while retaining managed-preference precedence. Explicit `false` stays disabled; strings such as `"true"` use the default instead of being coerced.

### Changed

- **One app, one executable** (`Package/`, `release.yml`): the package installs `/Applications/Utilities/Managed State Keeper.app` and nothing else. It no longer builds or ships `/usr/local/outset/Outset.app`, and no longer creates the `/usr/local/outset/outset` command; `PATH` finds `managedstatekeeper` through `/etc/paths.d/outset`, whose one line is the app's `Contents/MacOS` folder. On upgrade the postinstall removes the command and the engine bundle that older builds installed (without running anything in it or following a link in its place; a signed-in user's agents still loaded from that bundle are released first) and leaves every script folder under `/usr/local/outset` and its contents untouched. The launchd job definitions in the repository name the executable inside the app; labels, bundle identifiers and the package identifier are unchanged. Callers of `/usr/local/outset/outset` must call `/Applications/Utilities/Managed State Keeper.app/Contents/MacOS/managedstatekeeper` instead. The package now needs macOS 14 or later and its preinstall refuses an older Mac before changing anything.

- **Managed State Keeper preference alignment**: a missing background timeout now shows 30 seconds; choosing unlimited stores an explicit `0`. The network-wait setting uses the same boolean interpretation as the engine.

- **Logs split by context** (`Globals.swift`, `Logging.swift`, `SessionLog.swift`, `postinstall`): root runs log under `/Library/Managed State/logs`, which only root can write: root:wheel `0755`, files `0644`. User-context runs (login-every, login-once, on-demand) log under `~/Library/Logs/Managed State` in the same `YYYY-MM-DD/HHMMSS/` layout and never write to the root folder. The root folder is opened one component at a time without following symlinks, and every folder above `Managed State` must be root-owned and writable by no group or other, or root refuses it. On install, and on every root run, a folder or file left world-writable (`1777`/`0666`) by an earlier build is reset to root:wheel `0755`/`0644`; a symlink, a hard-linked file or any other entry inside it is removed rather than followed or re-moded. Managed State Keeper's Logs tab lists root runs and the signed-in user's runs under separate headings.

- **Root log location** (`Globals.swift`, `postinstall`): root-context runs now log to `/Library/Managed State/logs/outset.log` instead of `/usr/local/outset/logs/outset.log`. The directory is created (`0755`) if missing, and the installer moves any existing `outset.log*` history from the previous location. User-context runs continue to log to `~/Library/Logs/outset.log`.

- **Log line format** (`Logging.swift`): log file entries are now written as `[yyyy-MM-dd HH:mm:ss] LEVEL message` in local time, with the level padded to five characters and limited to `DEBUG`, `INFO`, `WARN` and `ERROR` (`default`/`info` map to `INFO`, `fault` maps to `ERROR`). Console and unified log output are unchanged.

- **Log rotation** (`Outset.swift`, `Boot.swift`): the daily rotation check (30 files retained) now runs on every invocation rather than only at boot, and compares the full calendar date rather than the day of month.

## [4.3.0] - 2026-03-05

### Fixed

- **Managed profile payload processing** (`Login.swift`, `Payloads.swift`, closes #64): three related bugs prevented scripts delivered via MDM managed profiles from running correctly when local Outset directories were empty. (1) The `login-privileged` trigger was only created when the local `login-privileged-once`/`every` directories were non-empty, so privileged scripts delivered exclusively via payload were silently skipped. The condition now also checks whether the payload itself contains privileged scripts. (2) `processPayloadScripts()` returned `true` (suppressing local directory fallback) even when the scripts dictionary was present but empty; it now tracks whether any script was actually dispatched. (3) Boot-once run-once tracking was written via a redundant manual `writeRunOncePlist` call after `processScripts()`, bypassing the deduplication check inside `processScripts`; the redundant call has been removed.

- **DMG package installation** (`installPackage`): corrected a variable assignment bug where the DMG mount path was used as the package path instead of the actual `.pkg`/`.mpkg` file path. Also fixed a loop that overwrote a single variable on each iteration, meaning only the last package in a DMG was ever installed. Packages found inside a mounted DMG are now collected into an array and each is installed in turn. The DMG is detached synchronously after all packages have been processed (no change in behaviour — `runShellCommand` has always been synchronous).

- **Network timeout** (`Boot.swift`): the configured `network_timeout` preference value was being divided by 10 before being passed to `waitForNetworkUp`, causing the actual wait to be ten times shorter than configured. For example, a configured value of 300 seconds would only wait 30 seconds. The value is now passed directly.

- **Privileged login trigger** (`Login.swift`): the condition that fires the `login-privileged` launchd trigger used `||` (OR) instead of `&&` (AND), meaning the trigger would only fire when *both* the `login-privileged-once` and `login-privileged-every` directories were non-empty. The corrected condition fires the trigger when *either* directory has content.

- **Array bounds crash** (`computeChecksum`): accessing `files[0]` before checking whether the array was empty could cause an index-out-of-bounds crash when called with an empty argument list. An early return guard has been added.

- **Log file path is now context-aware** (`Globals.swift`, `writeFileLog`): Outset runs in both root context (boot, login-privileged, on-demand-privileged) and user context (login-every, login-once, on-demand). The previous single log path (`/usr/local/outset/logs/outset.log`) is in a root-owned directory, so user-context runs could not write to it. The log path is now determined at runtime: root context continues to log to `/usr/local/outset/logs/outset.log`; user-context runs log to `~/Library/Logs/outset.log`. Log file permissions are `0o644` in both cases (previously `0o666`).

- **Force unwraps** (`writeFileLog`, `runShellCommand`): force-unwrapped `String(data:encoding:)` and `Data(string.utf8)` calls have been replaced with nil-coalescing fallbacks, removing potential crash points if encoding unexpectedly fails.

- **LaunchDaemon `Program` key** (`io.macadmins.Outset.on-demand-privileged.plist`, closes #72): the `Program` key was incorrectly typed as an `<array>` instead of a `<string>`. All LaunchDaemon plists now use the correct `<string>` type for the `Program` key as required by launchd.

### Changed

- **Console user is no longer a global variable**: `consoleUser` was previously stored as a mutable global, making it difficult to reason about and impossible to substitute in tests. It is now captured once at startup in `Outset.run()` and passed explicitly through the call chain to all functions that require it (`processLoginTasks`, `processLoginPrivilegedTasks`, `processLoginEveryTasks`, `processLoginOnceTasks`, `processOnDemandTasks`, `processOnDemandPrivilegedTasks`, `processItems`, `processScripts`, `processPayloadScripts`). Two additional globals that were only ever used inside `Boot.swift` (`loginwindowState`, `continueFirstBoot`) have been moved to local variables in that file.

### Added

- **Unit test target** (`OutsetTests`): a new `OutsetTests` test target has been added to the Xcode project using Swift Testing (`@Suite`, `@Test`, `#expect`). 27 tests cover:
  - `runIfNotIgnoredUser` — ignored-user skip logic and action execution
  - `checkFileExists` / `checkDirectoryExists` / `folderContents` — core file utilities
  - `createTrigger` / `pathCleanup` — trigger file creation and directory cleanup
  - `sha256` / `verifySHASUMForFile` / `computeChecksum` — checksum utilities including the empty-array guard
  - `OutsetPreferences` — default values, `CodingKeys` names, and JSON round-trip

- **Test coverage documentation** (`UntestableFunctionality.swift`): a source file in the test target documents every function not covered by automated tests, with a specific reason for each exclusion (`REQUIRES_ROOT`, `REQUIRES_FILESYSTEM_FIXTURE`, `REQUIRES_REAL_SHELL`, `REQUIRES_SYSTEM_STATE`, `REQUIRES_MDM`, `SIDE_EFFECTS_ONLY`).

- **Background script execution** (`ItemProcessing.swift`, `Shell.swift`, `Preferences.swift`): scripts whose filename begins with an underscore (e.g. `_my-task.sh`) are now dispatched concurrently on background threads while the remaining foreground scripts continue to execute sequentially. Outset waits for all background tasks to finish before it exits, so the overall run is not complete until every script has returned. Key details:
  - Background scripts are dispatched before foreground scripts begin, so they start immediately.
  - All log output from background scripts is tagged `[BG:pid=N]` and streamed line-by-line in real time, allowing background and foreground log lines to interleave naturally.
  - Run-once semantics are fully supported for background scripts; the run-once record is written only on successful exit, with thread-safe access via a serial dispatch queue.
  - A per-script timeout watchdog terminates a background script that exceeds the configured limit and logs an error.
  - A new optional preference key `background_script_timeout` (integer, seconds, default 30) sets the per-script timeout. Set it to `0` to wait indefinitely for background scripts to exit.

- **Ed25519 script signing** (`Checksum.swift`, `ItemProcessing.swift`, `Preferences.swift`, `Outset.swift`): scripts can now be signed with an Ed25519 private key, with the signature embedded directly in the script as a `# ed25519: <base64sig>` comment. When an MDM-delivered public key (`manifest_signing_key` preference) is present, every script must carry a valid embedded signature — scripts without a valid signature are refused with an error log. Key details:
  - The signed payload is the script content with any existing `# ed25519:` comment line stripped, so the signature is stable across re-signing.
  - The public key is delivered via MDM only (as a base64-encoded 32-byte raw Ed25519 key in `manifest_signing_key`). The private key never leaves the admin workstation.
  - Signing is fully self-contained: scripts with embedded signatures are version-control friendly and require no separate manifest file.
  - Applies to all script processing paths including MDM payload scripts (which carry their embedded signature in the base64-encoded script body).
  - New CLI commands: `--generate-keypair` generates a fresh Ed25519 keypair and prints both keys; `--sign-script-file <path> --signing-key <private-key-base64>` signs one or more scripts in place; `--verify-script <path> --public-key <public-key-base64>` verifies embedded signatures without executing the script (exits non-zero if any file fails, suitable for CI).

## [4.0] - 2023-03-23
### Added
- Initial automated build of Outset
