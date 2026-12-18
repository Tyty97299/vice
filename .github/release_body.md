# Vice 1.23.0 (build 35) — M33 HUD, smoke, crowd and car polish

Vice 1.23.0 is an unsigned iPhone build of the M33 polish pass. It keeps the UI style and gameplay rules from v1.22.0, fixes the remaining HUD overlaps, rebuilds smoke, spaces the crowds and refines the sedan, coupe, damage and character meshes.

## What changed in M33

- **HUD**: one top row and one bottom cluster solved by `M33HUDLayout`, with zero overlaps across 6.7" landscape, 6.1", SE portrait/landscape, normal and left-handed layouts, driving and on-foot, wanted 0 to 6. The HORN, HANDBRAKE and GET OUT cluster moves into the bottom-right cluster, the wanted panel fits the full `WANTED 6/6 · UNITS 7` line, the FISTS pill sits below the wanted panel, and the health pill no longer covers the MOVE joystick.
- **Settings switches**: the pause menu switches now show clear `ON`/`OFF` text and a moving knob instead of relying on colour alone.
- **Smoke**: tire, crash/impact, engine damage and rooftop chimney smoke use light, multi-puff, short-lived specs; the app emits crash and chimney smoke from the same rules and keeps the pool capped.
- **NPCs**: singles and spaced pairs only, loose three-person bus queues; city and beach specs total 48 pedestrians without blobs, and the snapshot crowd uses spaced pairs.
- **Cars and character**: shorter Harbor Sedan body and cabin with hood/trunk taper and tumblehome; lower, more raked red coupe cabin; lighter reflective side glass; larger broken lamp housings; one broad overlapping SUV roof dent; painted bumper skin with torn rims; thicker arms and legs on the player rig.
- **Gameplay**: UI style and gameplay rules stay unchanged apart from the crowd behaviour fixes.

## Screenshots

`Vice_v1.23.0_screenshots.zip` holds 254 offscreen PNGs, a manifest and a contact sheet:

- all 230 M32 shots kept with the same ids and cameras: the 212 3D shots and 15 UI shots inherited through M31/M32 plus the 3 M32 close-ups;
- 15 new M33 3D shots: smoke tire day/night, crash, engine, chimney, NPC wide/pair/night rain, sedan profile, coupe cabin, player on foot, damaged bumper, side glass, SUV roof dent and damaged headlight;
- 9 new M33 UI shots: four HUD matrix sheets, four worst-case HUD shots and the settings switches view.

## Build

- Version 1.23.0, build 35, tag `v1.23.0`.
- Assets: `Vice_v1.23.0.ipa` and `Vice_v1.23.0_screenshots.zip`.
- Unsigned IPA for sideloading.
- 87 Swift files (13 App, 54 Core, 20 Renderer), reusing the 39 @3x PNGs in `Vice/M29Assets`.
- Self-test covers M1 to M33 (version, HUD layout matrix, smoke specs, crowd spacing, 254-shot catalog, car/character markers, docs, workflow, changelog).
- `CHANGELOG.md` records every v1.23.0 CI run and fix plus the full build log.
