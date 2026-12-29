# Changes

Internal document revision: rev.1 | Last edited: 2026-12-29T05:25:30+00:00 | External document version: 1.0.0

## 0.7.0-dev.1 — December 27, 2026

- Changed: GoreeCloud Shade 0.2.0-dev, with an own status bar, in blue. It needs one more system permission, `DUMP`, to learn whether the page behind the bar is light.
- Fixed in it: Shade could stay away after unlocking with a PIN, and the VPN button always looked off.

Not released and not yet installed.

## 0.6.0-dev.1 — December 27, 2026

- New: the GoreeCloud start animation, night blue. LineageOS's own waits beside it as `bootanimation.zip.original` and comes back when the add-on goes.
- New: apps with system permissions. Each has its own list in the system. The phone check refuses a list that is not complete, because Android would not start with it. After an update such an app is left out when its list is missing.
- New: GoreeCloud Shade 0.1.0-dev, the own notification shade. It is off until you switch it on under Settings, Accessibility, Shade.
- Tested on a DE2117 phone on December 27, 2026: installed from recovery. After the restart every file matched and no crash was logged.

Not released, and not yet through a LineageOS update. Shade was not in daily use yet.

## 0.5.0-dev.1 — December 27, 2026

- New: GoreeCloud Memos 0.1.0-dev in the system.
- New: LineageOS's own Contacts, Browser, Music and Calculator are removed from the system. GoreeCloud Contacts is the only contacts app then.
- Fixed: the phone check refused an app when another package has a longer name that begins the same.
- Known: GoreeCloud Contacts does not answer other apps yet. Buttons such as "add to contacts" in Messages do nothing until it does. The part of Android that stores contacts, and Android's own window for picking one, stay.
- Tested on a DE2117 phone on December 27, 2026: installed from recovery. After the restart every file matched and no crash was logged.

Not released, and not yet through a LineageOS update.

## 0.4.0-dev.1 — December 26, 2026

- New: GoreeCloud Contacts 0.1.27 and Gallery 0.3.0-dev in the system, each with its own signing key. LineageOS's own Contacts and Gallery stay as fallbacks. GoreeCloud Contacts keeps its own address book, so other apps can't read its people yet.

Not released and not yet installed.

## 0.3.0-dev.1 — December 26, 2026

- New: GoreeCloud Dialer 0.4.0-dev in the system. It has its own signing key now. LineageOS's own phone app stays as a fallback.

- Tested: the phone's Dialer moved from the debug key to its own key with its data, then this version was installed from recovery on a DE2117 phone. Dialer is a system app and still the default phone app.

Not released, and not yet through a LineageOS update. No call was tested, because the phone has no mobile service.

## 0.2.0-dev.2 — December 26, 2026

- Fixed: Android did not notice a newer version of an app that was already in the system. It reads a system app again only when the app's folder is newer than its own note, and recovery's clock is in 1970. The package now sets a date of its own.
- Tested on a DE2117 phone: installed from recovery, then the December 25 LineageOS build installed once more with the LineageOS Updater. The three apps were kept, and AudioFX and FM Radio stayed away.

Not released.

## 0.2.0-dev.1 — December 26, 2026

- New: LineageOS's own AudioFX and FM Radio are removed from the system. The update script removes them again from every new LineageOS build.
- Changed: Identity 0.2.0-dev replaces 0.1.0-dev.
- Tested: installed from recovery on a DE2117 phone. Both apps were gone after the restart.

Not released.

## 0.1.0-dev.3 — December 26, 2026

- Fixed: LineageOS changes two lines of the update script when it carries it over, so the remove package would have left that file behind after an update. It now recognizes exactly this change.
- Tested: 0.1.0-dev.2 went through a LineageOS update from the November 6 to the December 25 build with the LineageOS Updater. All three apps, the list and the update script were in the new system, and none of the removed apps came back.

Not released. The fix itself is tested in the phone's shell, not yet from recovery.

## 0.1.0-dev.2 — December 26, 2026

- New: the add-on can remove other apps that were added to the system, and brings them back if the installation fails.
- Tested: installed from recovery on a DE2117 phone.
- Changed: the repository is now under the MIT license. It was "all rights reserved" before.
- Changed: the phone check uses only the phone on the USB cable, so a running emulator no longer gets in the way.

Not released, and not yet tested through a LineageOS update.

## 0.1.0-dev.1 — December 26, 2026

- New: a recovery add-on with GoreeCloud Launcher 0.20.32, APK Installer 0.3.0-dev and Identity 0.1.0-dev, a matching remove package, and a script that keeps both the add-on and privately listed items through LineageOS updates.
- New: a check of the connected phone before anything is installed.
- New: the six standard documents in this folder.
- Changed: tests now run apart from the check of the published LineageOS files, so an outage elsewhere cannot fail them.

Never installed. Replaced by 0.1.0-dev.2.

## December 9, 2026

- Compatibility list, daily check, boot animation generator and resource pack.

## Unreleased development changes

Added read-only manifest preview and refused conflicting stock-removal/keep paths and duplicate stock paths. No recovery script or shipped manifest change. No release or deployment.
