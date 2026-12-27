# Implemented features

| Feature | Evidence | Limits |
| --- | --- | --- |
| Recovery add-on: build, install steps, undo on failure, remove | Unit tests, and the installer's own tests in dash, BusyBox and the shell of the DE2117 phone. Installed from recovery on December 26, 2026: all four files matched after the restart | Undo and the remove package not yet run in recovery |
| Removing other added apps from the system, with undo | Same tests, and done from recovery on December 26, 2026: seven apps and one settings file were gone after the restart | Copies that hold data are uninstalled separately |
| Removing LineageOS's own AudioFX and FM Radio, also after updates | Unit tests and installer checks, and done from recovery and through a LineageOS update on December 26, 2026 | One update, with the same LineageOS build |
| Removing LineageOS's own Contacts, Browser, Music and Calculator | Installed from recovery on a DE2117 phone on December 27, 2026, and checked after the restart | Not yet through a LineageOS update |
| Apps with system permissions, and the start animation | Tested in temporary folders with the installer's own code, and on an Android 17 emulator | Installed on a DE2117 phone on December 27, 2026. Not yet through a LineageOS update |
| Update script for LineageOS updates | Same tests, and a real update from the November 6 to the December 25 build on December 26, 2026. The December 25 build was then installed once more | Two updates, with the LineageOS Updater. A LineageOS ZIP sent from recovery is not tested |
| Phone check before installing | Unit tests with a simulated phone, and a run against the real phone | Reads only |
| APK checks: checksum, package, version, signer, debug | Unit tests, and builds with the real APKs | Needs Android build-tools |
| Resource pack, boot animation file, compatibility list | Unit tests, daily check | The boot animation is a technical sample, not an approved design, and is not installed |
