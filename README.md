# GoreeCloud LineageOS Modifications

Private owner customization source for OnePlus Nord N200 (`dre`, DE2117). The public [GoreeCloud/lineage-os](https://github.com/GoreeCloud/lineage-os) owns upstream ROM, recovery and GApps metadata; this repository owns original modifications, profiles and qualification evidence. No original ROM ZIP, Google APKs, proprietary blobs, device serials, credentials or signing keys are stored here.

Current development target: LineageOS 24.0 / Android 17 ARM64, ROM build 2026-12-04, MindTheGapps 2026-11-27. `compatibility.json` pins exact publisher package identities. This is a metadata-only target, not a qualified flashable release. Any upstream package drift requires review, a matching lock, offline tests, signature and physical-device validation. Never auto-flash or automatically accept a new major Android version. Keep the stock recovery route and known-good rollback set.

## Initial customization
The original boot animation generator produces an Android-format `bootanimation.zip` asset for development only; it is **not** a recovery-flashable update. No system write commands are supplied. `profiles/default.json` describes proposed app/asset choices without installing anything. Use Google-free or optional GApps according to owner preference. Future signed recovery integration requires device-specific testing and explicit trust.

## Governance
GoreeCloud UI: consistent accessible experience; Mesh: future scoped interoperability; Identity: explicit authorization; Open Sync: app-state only; Wardveil: signature and qualification gates; GoreeShield: privacy and data minimization. Integrations are planned, not qualified.

Original modifications are reserved to GoreeCloud pending an explicit publication/license decision; see [LICENSE](LICENSE). Upstream projects and assets keep separate licenses.

## Build and compatibility checks

Run `python3 -B tools/check_compatibility.py` to compare the pinned package identities with the current public manifest (or `--manifest PATH` for offline checks). The [compatibility workflow](https://github.com/GoreeCloud/lineage-os-mods/actions/workflows/compatibility.yml) runs daily at 12:53 UTC, on pushes, and on manual dispatch. A mismatch or unavailable manifest fails the workflow. The upstream repository separately checks publisher drift, so a matching public pin is not proof that a newer upstream candidate does not exist. Never auto-update the private lock merely to turn CI green. Preserve prior locks in Git history, qualify an exact candidate, record evidence and update deliberately.

Run `python3 -B -m unittest discover -s tests -v` and `python3 -B tools/bootanimation.py /private/path/bootanimation.zip`. The generated 720x1600, 12 FPS, 12-frame Android animation asset is deterministic in the tested environment, not a recovery update. No overwrite; use a new output path. Review actual boot rendering, AVB/signing and installation/removal on the exact device before inclusion in a flashable package.
