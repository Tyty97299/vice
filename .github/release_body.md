# Vice 1.22.0 (build 34) — M32 car body shape pass

Vice 1.22.0 is an unsigned iPhone build of the M32 car body shape pass. It keeps the UI and gameplay from v1.21.0 and reshapes every car in the game.

## What changed in M32

- **Body shape**: smooth closed body loft with rounded shoulders, rounded rocker, gentle barrel, fender haunches over each axle and a raised character crease at 60% body height.
- **Cabins and glass**: curved roofs with tumblehome and a crowned centre, sloped windshield frames, curved raked windshield and rear glass grids, flush A/B/C pillars and slim seals with no hard vertical side seam.
- **Details**: real door seams and recessed handles that follow the curved body side, hood and trunk shut lines, curved police roof panel and door livery, curved hatch glass on the SUV.
- **Rear end and bumpers**: wrap-around rear lamps with dark bezel, red lens ribs, reverse lamp and quarter-panel wrap; separate shaped front and rear bumpers with corner wraps, recessed rear plate pocket, diffuser fins and twin exhaust tips.
- **Wheels**: `M32BodyCraft` tucks tyres 0.030 m inboard so they sit inside the rolled arch flare, with full-lock and compression clearance checked for every car kind.
- **Damage**: smooth concave dent bowl with a graded dark primer centre, thin raised creased rim and minimal scratches on roof, hood, trunk and doors; bent wrap-around damaged bumper cover with visible grille cavity, crossmember, brackets, fasteners and plate, kept inside the car's collision bounds.

## Screenshots

`Vice_v1.22.0_screenshots.zip` holds 230 offscreen PNGs, a manifest and a contact sheet:

- all 227 M31 shots kept with the same ids, cameras, targets, fov and car setup: all 220 M30 shots (the 204 `m29_*` shots, `m30_204_punchHitTarget` and 15 UI shots) plus 7 `m31_*` close-ups;
- 3 new M32 close-ups: `m32_227_damagedBumperCorner`, `m32_228_rearLampCloseUp`, `m32_229_bodySideShoulder`.

## Build

- Version 1.22.0, build 34, tag `v1.22.0`.
- Assets: `Vice_v1.22.0.ipa` and `Vice_v1.22.0_screenshots.zip`.
- Unsigned IPA for sideloading.
- 85 Swift files (13 App, 52 Core, 20 Renderer), reusing the 39 @3x PNGs in `Vice/M29Assets`.
- Self-test covers M1 to M32 (version, body/wheel rules, damaged bumper bounds, 230-shot catalog, source markers, docs, workflow, changelog).
- `CHANGELOG.md` records every v1.22.0 CI run and fix plus the full build log.
