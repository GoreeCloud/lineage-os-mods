# Roadmap

Internal document revision: rev.1 | Last edited: 2026-12-29T05:25:30+00:00 | External document version: 1.0.0

1. **Add-on works on the phone.** Done on December 26, 2026: installed from recovery, checked, updated LineageOS and checked again.
2. **More of my apps** (now). Each app gets its own release key first.
3. **Look and defaults.** Boot animation, wallpaper, colors and settings after the drawings are approved.
4. **Own build.** A complete LineageOS build with these changes inside, once there is a computer that can make one.

Gate for each step: the step before it is tested on the phone, and there is a way back.

## Modular architecture

After recovery and permission qualification, incrementally develop manifests, profiles, resolver, native manager and intelligent diagnostics. Preserve existing recovery and OTA paths; no automatic flashing.
