# Implemented features

| Feature | Evidence | Limits |
| --- | --- | --- |
| Recovery add-on: build, install steps, undo on failure, remove | Unit tests, and the installer's own tests in dash, BusyBox and the shell of the DE2117 phone | Not yet run in recovery |
| Removing other added apps from the system, with undo | Same tests, and the phone check on the real phone | Not yet run in recovery. Copies that hold data are uninstalled separately |
| Update script for LineageOS updates | Same tests, with a stand-in for LineageOS's functions | Not yet run in a real update |
| Phone check before installing | Unit tests with a simulated phone, and a run against the real phone | Reads only |
| APK checks: checksum, package, version, signer, debug | Unit tests, and a build with the three real APKs | Needs Android build-tools |
| Resource pack, boot animation file, compatibility list | Unit tests, daily check | The boot animation is a technical sample, not an approved design, and is not installed |
