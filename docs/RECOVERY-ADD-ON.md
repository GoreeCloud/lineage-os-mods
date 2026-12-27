# Recovery add-on

Status: development. Installed from recovery on one DE2117 phone on December 26, 2026, and checked after the restart. It also came through an update with the LineageOS Updater to the December 25 build.

The add-on is one ZIP for LineageOS recovery. It puts the apps listed in [`addon/addon.json`](../addon/addon.json) into the system, and adds a script that keeps them when LineageOS updates. A second ZIP takes them out again. It is for LineageOS 24 (Android 17) on the OnePlus Nord N200 (`dre`) only.

The official LineageOS ZIP stays as it is. Nothing is unpacked, changed or signed again.

## What it checks

| When | Check |
| --- | --- |
| Building | Each APK has the reviewed checksum, package, version and signer. Debug keys, debug builds and compressed native libraries are refused. |
| Before the restart | `tools.phone` compares the connected phone: version, partitions, battery, free space, and the signer of every installed copy. A different signer would make Android erase that app's data, so it stops. |
| In recovery, before writing | Every file is complete and unchanged, the phone and Android version are right, and there is space. |
| While writing | Each file is written beside the old one, compared, then swapped in. If a step fails, the old files go back. |
| After writing | Every file is read back. A list of what was installed is kept in `/product/etc/goreecloud/addon.list`. |

## Build

You need Python 3 and Android build-tools. Put the APKs in a private folder, each named `<package name>.apk`.

    python3 -B -m tools.addon build out/addon.zip --apks /private/apks
    python3 -B -m tools.addon build out/addon-remove.zip --mode remove
    python3 -B -m tools.addon check out/addon.zip

Other things you added to the system yourself can be kept through updates too. List them, one folder or file per line such as `product/app/Example`, in a private file under `local/`, which Git ignores, and add `--keep local/keep.txt`. The add-on does not install or remove these.

## Remove other apps from the system

Apps that someone added to the system can be removed completely, not just turned off. List each app's folder, such as `product/app/Example`, or a settings file in `product/etc/sysconfig/`, in a private file under `local/` and add `--drop local/drop.txt` to the build.

- Only whole app folders and single settings files are accepted. The phone check refuses anything that LineageOS or another add-on put there.
- In recovery the apps are first moved aside. They are deleted only after everything else was installed and read back, so a failure brings them back.
- **An app that was updated since also has a normal copy with its data.** Android keeps that copy as an ordinary app after the restart. Save what you need, then remove it for good, with its data: `adb -d uninstall <package name>`.
- If the app was a default, such as the phone app or the password service, choose the new one first.

The remove package below does not bring these apps back. Install them again from their own source.

## Remove LineageOS's own apps

`stock_removed` in `addon/addon.json` lists apps of LineageOS itself that must go, now AudioFX (the equalizer), FM Radio, Contacts, Browser, Music and Calculator. They are part of every LineageOS build, so the update script deletes them again after each update. The phone check confirms that each folder holds exactly the app that is named. A few small support files that only these apps used stay behind without effect.

To get one back, take it off the list, build and install the add-on again, and then update LineageOS. After removing the whole add-on, the next LineageOS update brings them back.

## Install

1. Make a backup of what matters on the phone.
2. Connect the phone and check it. This also saves the files that would be replaced:

       python3 -B -m tools.phone out/addon.zip --backup /external/before

3. Restart into recovery's sideload screen: `adb -d reboot sideload`. If it does not open by itself, choose **Apply update**, then **Apply from ADB**.
4. Send the package: `adb -d sideload out/addon.zip`.
5. Recovery says that the signature could not be verified, because it trusts only LineageOS's own key. Compare the checksum from step 2's build first, then choose **Yes**.
6. Wait for **Done**, go back and choose **Reboot system now**.

## Remove or go back

Sideload the remove package in the same way. It deletes only files that are on the installed list and unchanged. An app that also has a normal copy keeps working from that copy. The kept items stay on the phone, but no longer survive an update.

If the phone does not start, sideload the official LineageOS ZIP of the same or a newer date from recovery, without erasing data. That replaces the whole system.

## Updates

LineageOS runs `/system/addon.d/60-goreecloud.sh` during an update of the same main version. It copies the add-on and the kept items to the new system. A file that does not fit completely is left out, so no broken app stays behind. A new main version, such as LineageOS 25, needs a new add-on.

## Apps with system permissions

An app marked `privileged` in `addon/addon.json` goes to `/product/priv-app`, and its `permissions` become a list in `/product/etc/permissions`. **Android does not start when such an app asks for a system permission that its list does not have.** Three checks prevent that: the build refuses a permission that the app does not ask for, `tools.phone` compares the app with the phone's own rules, and the update script leaves the app out when its list was lost.

## The start animation

`/product/media/bootanimation.zip` is the only file of LineageOS that the add-on replaces. The original waits beside it and comes back when the add-on is removed. After a LineageOS update the new original waits there instead. The picture comes from `assets/boot-animation`.

## Add an app

An app can go in when it has its own release key, is not a debug build, and is wanted on every start of the phone. Add it to `addon/addon.json` with the checksum and signer printed by `apksigner verify --print-certs`, raise the version, and run the tests.
