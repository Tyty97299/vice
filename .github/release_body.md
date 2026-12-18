# Vice 1.21.0 (build 33) — M31 vehicle craft pass

Vice 1.21.0 is an unsigned iPhone build of the M31 vehicle craft pass. It keeps the UI from v1.20.0 and upgrades every car in the game.

## What changed in M31

- **Wheels**: rounded tyres with sidewall detail, tread grooves, tread blocks and shoulder lugs around deep 14-spoke alloy rims with dish, lip, hub, five lug nuts, brake disc and red caliper. Shared `M31VehicleCraft` wheel fit rules seat wheels in the arches for sedan, coupe, SUV, police, traffic and rival cars with no clipping.
- **Body**: flatter panels, calmer paint/clearcoat and glass shaders, no dark reflection blobs and no pale-blue glowing trim; satin arch flares, sill, shoulder line, real door seams, handles, dark window trim and mirrors; the long side bar is gone.
- **Bumpers and lights**: wrap-shaped bumpers, grille inset, flush headlight lenses with projectors and DRL strip, flat inset rear clusters with no red eyebrow bar, diffuser fins and exhaust tips.
- **SUV and coupe**: upright SUV tailgate with flat hatch glass, roof rails and spoiler; longer, lower coupe roof; coupe police roof panel aligned to it.
- **Damage**: faceted folded dent mesh with sharp creases, displaced edges and primer scratches placed on the hood, trunk, doors and roof; formed hanging bumper with drooping end; broken lamp with housing and shards.

## Screenshots

`Vice_v1.21.0_screenshots.zip` holds 227 offscreen PNGs, a manifest and a contact sheet:

- all 220 M30 shots kept with the same ids, cameras and content (`m29_*` 204, `m30_204_punchHitTarget`, 15 UI shots);
- 7 new M31 close-ups: `m31_220_wheelCloseUp`, `m31_221_damagedFrontThreeQuarter`, `m31_222_damagedRearThreeQuarter`, `m31_223_roofDent`, `m31_224_suvRear`, `m31_225_suvSide`, `m31_226_coupeSide`.

## Build

- Version 1.21.0, build 33, tag `v1.21.0`.
- Assets: `Vice_v1.21.0.ipa` and `Vice_v1.21.0_screenshots.zip`.
- Unsigned IPA for sideloading.
- 83 Swift files (13 App, 51 Core, 19 Renderer), reusing the 39 @3x PNGs in `Vice/M29Assets`.
- Self-test covers M1 to M31 (version, wheel fit, 227-shot catalog, source markers, docs, workflow, changelog).
- `CHANGELOG.md` records every v1.21.0 CI run and fix plus the full build log.
