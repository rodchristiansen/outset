Outset
======

![Outset Icon](https://github.com/macadmins/outset/blob/78002def008bea2a51f793e0cd033fe71ff81c9b/Outset/Assets.xcassets/AppIcon.appiconset/Outset.png_128x128.png?raw=true) 

Outset is a utility application which automatically processes scripts and packages during the boot sequence, user logins, or on demand.

[Check out the wiki](https://github.com/macadmins/outset/wiki) for more information on how to use Outset or find out [how it works](https://github.com/macadmins/outset/wiki/FAQ).

## Requirements
+ macOS 14+

## Usage

The command is `managedstatekeeper`, the one executable inside `/Applications/Utilities/Managed State Keeper.app`. The package puts its folder on `PATH` through `/etc/paths.d/outset`, so a new shell finds it by name; a script or launchd job should call it by its full path:

	/Applications/Utilities/Managed State Keeper.app/Contents/MacOS/managedstatekeeper --on-demand

Started with no options it opens the window; with any option below it runs the engine.

	OPTIONS:
		--boot                  Used by launchd for scheduled runs at boot
		--login                 Used by launchd for scheduled runs at login
		--login-window          Used by launchd for scheduled runs at the login window
		--login-privileged      Used by launchd for scheduled privileged runs at login
		--on-demand             Process scripts on demand
		--login-every           Manually process scripts in login-every
		--login-once            Manually process scripts in login-once
		--cleanup               Used by launchd to clean up on-demand dir
		--add-ignored-user <username>
								Add one or more users to ignored list
		--remove-ignored-user <username>
								Remove one or more users from ignored list
		--add-override <script> Add one or more scripts to override list
		--remove-override <script>
								Remove one or more scripts from override list
		--checksum <file>       Compute the checksum (SHA256) hash of the given file. Use the keyword 'all' to compute all
								values and generate a formatted configuration plist
		--version               Show version number
		-h, --help              Show help information.


## Credits

Outset 4 is a swift port of outset by [Joseph Chilcote](https://github.com/chilcote)

Maintained by [MacAdmins Open Source](https://macadmins.io) and [Bart Reardon](https://github.com/bartreardon) 


### Feature Support

Recent version of macos restrict the installation of `.mobileconfig` files in a useful way outside of MDM and from macOS 11 Big Sur onwards, the `profiles` command can no longer be used to install configuration profiles, so makes no sense to continue support for this feature.

Future releases may also remove the capability to install packages as this also is something that is better served from your MDM or other application management toolkit.

#### Classic Outset
Classic outset is available if required [as a legacy release](https://github.com/macadmins/outset/tree/main/legacy)

_Note: Classic outset, while available in this repository, is no longer maintained and there are no plans for any future updates_ 

---

#### Install layout

One app holds the one executable. The engine, the Prefs / Run / Logs window and the privileged helper are all the same file:

`/Applications/Utilities/Managed State Keeper.app/Contents/MacOS/managedstatekeeper`

| Path | Purpose |
|---|---|
| `/Applications/Utilities/Managed State Keeper.app` | The app, with its launchd job definitions in `Contents/Library` |
| `/etc/paths.d/outset` | One line, the app's `Contents/MacOS` folder, which puts the command on `PATH` |
| `/Library/LaunchDaemons/io.macadmins.Outset.*.plist`, `/Library/LaunchAgents/io.macadmins.Outset.*.plist` | The launchd jobs, each running the executable inside the app |
| `/usr/local/outset/` | The script folders (`boot-once`, `login-every`, `on-demand`, ...). The package installs nothing here |

There is no `/usr/local/outset/Outset.app`, no `/usr/local/outset/outset` command and no link in `/usr/local/bin`. On upgrade the package removes the command and the engine bundle that older builds installed, and leaves every script folder and its contents as they are.

#### Agents

The launchd jobs run Outset in its various modes of operation during boot or login.

These include the `AssociatedBundleIdentifiers` key so under macOS 13 or later, Login Items shows them under the Managed State Keeper title and icon.

## Building the project

Build the app bundle, then the package that carries it:

```
make -C ManagedStateKeeper app VERSION=2026.01.31.0900
```

```
Package/buildReleasePackage.zsh 2026.01.31.0900 "ManagedStateKeeper/build/pkg-root/Applications/Utilities/Managed State Keeper.app" artifacts
```

That writes `artifacts/Outset-<version>.pkg`, unsigned. Set `SIGNING_IDENTITY_APP` for the first step to sign the bundle; see `ManagedStateKeeper/README.md`.

## License

       Copyright Mac Admins Open Source

       Licensed under the Apache License, Version 2.0 (the "License");
       you may not use this file except in compliance with the License.
       You may obtain a copy of the License at

       http://www.apache.org/licenses/LICENSE-2.0

        Unless required by applicable law or agreed to in writing, software
        distributed under the License is distributed on an "AS IS" BASIS,
        WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
        See the License for the specific language governing permissions and
        limitations under the License.
