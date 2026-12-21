# Vice

An original open-world crime action game for iPhone, set in the fictional
sun-soaked coastal city of Marisol in 1987. Swift + Metal 3. Everything runs on
the phone: no server, no account, no network at runtime.

Vice is its own game. It is not a port, clone, or fan project of any existing
title. The city, characters, story, brands, radio, map, art, and audio are
original to this project.

## Status: v1.27.0 (build 39) — M37 Layout, Control Hooks, AAA Graphics Pass and 324 Shots

Vice 1.27.0 is the current release (93 Swift files: 13 App, 58 Core, 22 Renderer; 32 shader functions). It builds on v1.26.0 (M36 cloud UI test and visible fixes), v1.25.0 (M35 graphics Phase 2, closed roofs and clear headlights), v1.24.0 (M34 graphics Phase 1, handling and pursuit), v1.23.0 (M33 HUD, smoke, crowd and car polish), v1.22.0 (M32 car body shape
pass), v1.21.0 (M31 vehicle craft pass), v1.20.0 (M30 UI + graphics pass),
v1.19.0 (M29 gameplay + HUD pass),
v1.18.0 (M28 quality pass),
v1.17.0 (M27 realism pass),
v1.16.0 (M26 realism pass),
v1.15.0 (M25 visual polish
pass), v1.14.0 (M24 visual
fidelity pass), v1.13.0 (M23 full PBR,
ACES and golden-hour polish), v1.12.0 (M22 thermal and performance smarts and
city life), v1.11.0 (M21 lighting, Marisol art and street materials), v1.10.0 (M20 realistic pedestrians and crowd behavior),
v1.9.0 (M19 Phase 1 engine, reflections and HUD), v1.8.0 (M18 final review
sweep), v1.7.0 (M17 city look and bug sweep), v1.6.0 (M16 animation and
street life), v1.5.0 (M15 HUD, art polish and slower wanted), v1.4.0 (M14
look pass), v1.3.1 (launch crash hotfix, LayoutSafety) and v1.3.0 (M13
combat, firearms and consequences), and keeps every earlier feature.

### M37 update

- **Layout and control hooks**: main menu logo/button stacks are laid out
  without overlap; HUD chips hide under first-run, graphics, phone and pause
  modals; the phone tab bar clears the PHONE title; the graphics overlay is a
  real ScrollView with a sticky header, 44 pt tappable rows, unscaled switches
  and 375 pt-safe labels. `btn_run`, `btn_sprint`, overlay switches and the
  master slider verify their real handlers and return `hook-ok`.
- **CI notes**: `docs/CI-FAILURES.md` now holds the merged newest-first rows
  from the five M36 CI section files, which are deleted.
- **Graphics**: FXAA on Medium and above, restored night clearcoat
  reflections, stronger wet-night puddle and rain ripples, and a new Golden
  hour sky preset; Low stays single-pass and light.
- **Core**: `M36Core.swift` adds `M37Version` (1.27.0, build 39),
  `M37ReleaseRules` and `M37SnapshotCatalog` (324 shots). `M13Version` and
  `M33Version` forward to `M37Version`.
- **Release**: `Vice_v1.27.0.ipa` and `Vice_v1.27.0_screenshots.zip` under tag
  `v1.27.0`; 324 offscreen shots (the 300-shot catalog kept with the same ids
  and cameras plus 24 M37 feature shots across six conditions and four
  districts).
- **Shots**: `M37SnapshotCatalog` keeps the 300 shots and adds `m37_300_*` to
  `m37_323_*` (day, golden hour, dusk, night, rain, wet night; Ocean Drive,
  Downtown, Coral Hotel, Marina).

### M36 update

- **Cloud UI test**: `.github/workflows/ui-test.yml` builds the app for the
  iPhone simulator on the arm64 `macos-15` runner, launches the app with `xcrun simctl`,
  drives every screen and control through the app's `-m36uitest` host command
  link (`Documents/m36_cmd.json` in, `Documents/m36_dump.json` layout dump
  out), asks the app for an in-process frame grab (Metal drawable plus UIKit
  overlay layers written to `Documents/m36_shot_<seq>.jpg`, with
  `xcrun simctl io screenshot` as fallback) and saves resized PNG screenshots
  in `ui-shots` (500-10,000 shot gate, 60-minute job cap) and writes
  `ui-test-report.json` plus `ui-test-report.md`.
  `Tools/m36_ui_test.py` plans and runs the scenario matrix (day, sunset,
  night, rain; beach, downtown, residential, industrial; landscape and
  portrait lock evidence; 393 pt and 375 pt devices).
- **Core**: `M36Core.swift` adds `M36Version` (1.26.0, build 38),
  `M36ReleaseRules`, `M36FixRules`, `M36UIRules`, `M36LaunchOptions` and
  `M36SnapshotCatalog` (300 shots). `M13Version` and `M33Version` forward to
  `M36Version`.
- **Visual fixes**: clean car glass with no speckle dots, calmer night red
  paint, brighter faces, larger hands with separated fingers, relaxed arms,
  no hanging damaged bumper slabs, lighter broken lamp recess, near-black
  police roof bar with red and blue lenses, framed facade windows with floor
  bands, rounder coupe and sedan silhouettes, and darker sidewalk concrete
  with larger slabs. `CityMeshesM35.swift` keeps the M35 roofs and headlights.
- **Release**: `Vice_v1.26.0.ipa` and `Vice_v1.26.0_screenshots.zip` under tag
  `v1.26.0`; 300 offscreen shots (288 inherited with the same ids and cameras
  plus `m36_288_*` to `m36_299_*`).
- **Docs**: `docs/CI-FAILURES.md` logs every failed cloud run. Final UI run 50734971552 passed with 570 real screenshots in 21.4 minutes (all 11 screens, 0 dead controls, 0 crashes, 0 hangs); its report lists the remaining overlap and clipped-text findings.

### M35 update

- **Closed roofs**: `M35Core.swift` adds `M35Version` (1.25.0, build 37),
  `M35ReleaseRules`, `M35RoofRules`, `M35HeadlightRules`, `M35BumperRules`,
  `M35QualityProfile`, `M35SnapshotCatalog` (288 shots) and Phase 2 GPU tables.
  `M13Version` and `M33Version` forward to `M35Version`. Every cabin car
  (sedan, coupe, muscle, taxi, police, SUV, van, pickup) gets the closed roof
  shell and greenhouse from `CityMeshesM35.swift`; only the convertible stays
  open.
- **Night streaks and headlights**: clearcoat neon glow removed, clustered
  specular gated to night smooth surfaces and capped; headlight ground fans
  reduced; clear lens cluster with housing, reflector bowls, LED strip and projector.
- **Bumper, characters, materials**: one-piece damaged bumper cover; rebuilt
  skinned police uniform with badge, buttons, epaulettes, duty belt, holster,
  stripes and gloves; rebuilt road, sidewalk, promenade, lane paint, soft
  sunset sun and individual lit facade windows.
- **Phase 2 renderer**: Medium/High add SSGI gather and denoise kernels,
  probe table, four 256 px local light shadow tiles, light shafts, layered
  distance fog and AgX tone mapping; Low keeps the exact M34 workload.
- **Release**: `Vice_v1.25.0.ipa` and `Vice_v1.25.0_screenshots.zip` under tag
  `v1.25.0`; 288 shots (278 inherited with the same ids and cameras plus
  `m35_278_*` to `m35_287_*`).

### M34 update

- **Vice Engine graphics Phase 1**: `M34Core.swift` adds `M34Version`
  (1.24.0, build 36), `M34ReleaseRules`, the `M34FrameRing` three-slot frame
  ring, `M34ResourceTable` material/frame/light tables with argument-buffer
  fallback, `M34EngineMath` (ACES + AgX, cluster index), `M34ClusterRules` and
  `M34QualityProfile` tiers with complete fallbacks. `M34Gameplay.swift` adds
  the handling, pursuit, dent and crack rules. `M13Version` and
  `M33Version` forward to `M34Version`.
- **Quality tiers**: Low stays close to the v1.23.0 workload (8 lights,
  legacy 8-lamp fill, cubemap reflections, ACES, no flake, opaque glass);
  Medium adds 12 clustered lights, AgX, clearcoat flake and SSR; High adds 16
  clustered lights, soft PCF shadows, probe-assisted reflections and wet-road
  boost.
- **Visible graphics**: `M34LightRig` feeds 16 shared lights (warm street
  lamps, neon accents, car headlights, red/blue police bars) into clustered
  lighting; `Shaders.metal` adds `m34AgxToneMap`, blended flag-32 car glass
  (`m34GlassFragment`), layered clearcoat reflections with city/neon glow and
  stronger wet-road reflections. `M34SmokeRules` drives soft alpha
  camera-facing billboards (`m34SmokeVertex` / `m34SmokeFragment`) with grey
  gradient, soft radial falloff, low emission and no bloom blowout.
- **Damage and meshes**: damaged cars select real deformed body/roof
  prototypes from `M34DentRules` (no pasted dent patches); `CityMeshesM34.swift`
  rebuilds one attached crumpled bumper cover, a dark broken headlight housing
  with flat glass shards, small glass-only crack overlays and shattered panes;
  car side glass is tinted/reflective with a dark cabin interior; character
  arms, legs, elbows, knees, hands and fingers are thicker.
- **Driving**: `M34HandlingRules` gives speed-sensitive steering lock,
  auto-centering, smoother throttle ramp, stronger ABS-like brakes, more grip
  and downforce, stability assist against spins and softer collision response,
  proven by a headless handling self-test.
- **Police**: `M34PursuitRules` spawns units explicitly ahead and behind,
  closes distance at wanted 2/4/6, rams/PITs at close range, boxes at 4+ stars
  and deploys officers on foot when the player stops; lights and siren stay on.
- **Snapshots**: `M34SnapshotCatalog` defines 278 shots: all 254 v1.23.0 shots
  kept with the same ids and cameras plus 24 new M34 3D shots
  (`m34_254_smoke_tire_day_close` to `m34_277_handling_stability_frame`).
- **Changelog**: `M34ChangelogRules` and `Tools/check_changelog.py` require
  every version from 1.0.0 to 1.24.0, build 36, 278 shots and the
  `### Build log v1.24.0` section.

### M33 update

- **HUD layout**: `M33Core.swift` adds `M33Version` (1.23.0, build 35),
  `M33ReleaseRules`, `M33Screens` with 6.1" sizes, `M33HUDLayout` (72-case
  overlap, safe-area and text-fit solver), `M33SmokeRules`, `M33CrowdRules`,
  `M33SnapshotCatalog` (254 shots) and `M33ChangelogRules`. `M13Version`
  forwards to `M33Version`.
  `M33HUDDraw.swift` renders the new HUD, matrix sheets, worst-case shots and
  ON/OFF settings switches; the app detaches the old HUD constraints and
  applies the solver frames in `GameViewController`.
- **HUD and settings**: one top row and one bottom cluster that never overlap;
  HORN/HANDBRAKE/GET OUT sit in the bottom cluster, wanted text fits
  `WANTED 6/6 · UNITS 7`, the FISTS pill is below wanted, the health pill
  clears the MOVE joystick, and settings switches show ON/OFF text.
- **Smoke**: multi-lobe light-grey smoke puffs for tire, crash/impact, engine
  and rooftop chimney smoke; day and night close shots use deterministic
  puffs from `M33SmokeRules`.
- **NPCs**: singles and spaced pairs in city and beach crowds, loose
  three-person bus queues, 48 total pedestrians, spaced snapshot pairs.
- **Cars and character**: compact Harbor Sedan body/cabin with hood/trunk
  taper and tumblehome; lower raked red coupe cabin; lighter reflective glass;
  larger broken lamps; one broad SUV roof dent; painted torn bumper cover;
  thicker player arms and legs.
- **Snapshots and release**: 254 offscreen pictures: all 230 M32 shots kept
  with the same ids and cameras, plus 15 M33 3D shots (`m33_230_smoke_tire_day`
  to `m33_244_damaged_headlight_close`) and 9 M33 UI shots
  (`m33_245_hud_matrix_landscape_right` to `m33_253_ui_settings_switches`);
  manifest and contact sheet in `Vice_v1.24.0_screenshots.zip`;
  `Vice_v1.24.0.ipa` under tag `v1.23.0`; 90 Swift files (13 App, 54 Core,
  20 Renderer), reusing the 39 @3x PNGs in `Vice/M29Assets`.

### M32 update

- **Car body shape pass**: `M32Core.swift` adds `M32Version` (1.22.0, build 34),
  `M32ReleaseRules`, `M32BodyCraft`, `M32SnapshotCatalog` (230 shots) and
  `M32ChangelogRules`. `M13Version` forwards to `M32Version`.
  `CityMeshesM32.swift` adds the smooth closed body loft, curved grid
  greenhouse, wrap-around rear lamp and shaped bumper helpers.
- **Body and cabins**: rounded shoulders and fender haunches, curved roofs
  with tumblehome, sloped windshield frames, curved raked glass grids, flush
  pillars and seals with no hard vertical side seam; surface-following door
  seams, recessed handles, raised character crease and panel shut lines.
- **Bumpers, lamps and damage**: separate shaped front and rear bumpers with
  corner wraps, recessed rear plate pocket, diffuser and exhaust tips;
  wrap-around rear lamps with bezel, lens ribs, reverse lamp and quarter-panel
  wrap; bent wrap-around damaged bumper cover with visible grille cavity,
  brackets and fasteners kept inside collision bounds; smooth concave dent
  bowl with graded primer centre and thin raised creased rim.
- **Wheel fit**: `M32BodyCraft` tucks tyres 0.030 m inboard inside the rolled
  arch flare and keeps full-lock and compression clearance on every car kind.
- **Snapshots and release**: 230 offscreen pictures: all 227 M31 shots kept
  with the same ids, cameras and car setup, plus 3 M32 close-ups
  (`m32_227_damagedBumperCorner`, `m32_228_rearLampCloseUp`,
  `m32_229_bodySideShoulder`), manifest and contact sheet in
  `Vice_v1.22.0_screenshots.zip`; `Vice_v1.22.0.ipa` under tag `v1.22.0`;
  85 Swift files (13 App, 52 Core, 20 Renderer), reusing the 39 @3x PNGs in
  `Vice/M29Assets`.

### M31 update

- **Vehicle craft pass**: `M31Core.swift` adds `M31Version` (1.21.0, build 33),
  `M31ReleaseRules`, `M31VehicleCraft`, `M31SnapshotCatalog` (227 shots) and
  `M31ChangelogRules`. `M13Version` forwards to `M31Version`.
- **Wheels**: `addM5Wheel` builds a rounded tyre with sidewall ribs, tread
  grooves, 28 tread blocks and shoulder lugs around a deep 14-spoke alloy rim
  with dish, lip, hub, five lug nuts, brake disc and red caliper. Shared
  `M31VehicleCraft` fit rules seat every wheel in its arch for sedan, coupe,
  SUV, police, traffic and rival cars with no clipping.
- **Body, bumpers and lights**: flatter panels and calmer paint/clearcoat and
  glass shaders; pale-blue arch glow and odd long side bar removed; satin
  painted arch flares, sill, shoulder line, door seams, handles, dark window
  trim and mirrors; wrap-shaped bumpers, grille inset, flush headlight lenses
  with projectors and DRL strip; flat inset rear light clusters with no red
  eyebrow bar; upright SUV tailgate with flat hatch glass.
- **Damage**: faceted folded dent mesh with sharp creases, displaced edges and
  primer scratches placed on hood, trunk, doors and roof with the right
  surface normal; formed hanging bumper with drooping torn end and brackets;
  broken lamp clusters with glass shards; visible roof dent in the roof shot.
- **Snapshots and release**: 227 offscreen pictures: all 220 M30 shots kept
  with the same ids, cameras and content, plus 7 M31 close-ups
  (`m31_220_wheelCloseUp` to `m31_226_coupeSide`), manifest and contact sheet
  in `Vice_v1.21.0_screenshots.zip`; `Vice_v1.21.0.ipa` under tag `v1.21.0`;
  83 Swift files (13 App, 51 Core, 19 Renderer), reusing the 39 @3x PNGs in
  `Vice/M29Assets`.

### M30 update

- **UI and graphics pass**: `M30Core.swift` adds `M30Version` (1.20.0,
  build 32), `M30ReleaseRules`, `M30Screens`, `M30HUDLayout`,
  `M30DamageCardLayout`, `M30DamageRules`, `M30PauseRules`,
  `M30SnapshotCatalog` (220 shots) and `M30ChangelogRules`.
  `M30HUDDraw.swift` is the shared CoreGraphics HUD and UI shot renderer.
- **Settings and pause panels**: centred, safe-area padded, sized to content,
  no clipped rows, compact right-aligned toggles; tested at iPhone 15 Pro+
  393 pt portrait and landscape and at 375 pt width; works from pause and the
  main menu, and Back returns to the right origin.
- **CAR DAMAGE card**: title `CAR DAMAGE`, damage percent on its own line,
  five zone labels in a tidy column, diagram in its own area, worst zone
  highlighted in the diagram and its label, compact 196x110 pt card, readable
  at 3%, 50% and 100%.
- **HUD**: clean spacing around the minimap for money, wanted and HORN pills;
  glass chip pause button with blur and two white bars; visible translucent
  MOVE joystick; punch, live wanted stars, bottom-left health, GET OUT and
  HANDBRAKE kept.
- **Graphics**: mid-size Harbor SUV (4.48 m long, 1.64 m tall) with a compact
  upright cabin, flat roof and rails and wheels seated in the arches; clean
  dark reflective glass with no speckle; localized shallow dents, creases and
  primer scratches with no oval blob or hood bulge; punch close-up shows the
  target character; stronger, tighter paint clearcoat.
- **Snapshots and release**: 220 offscreen pictures: the 204 M29 shots
  unchanged under `m29_` ids, 1 M30 punch close-up and 15 M30 UI shots at real
  phone point sizes, plus manifest and contact sheet.
  `Vice_v1.20.0.ipa` and `Vice_v1.20.0_screenshots.zip` under tag `v1.20.0`;
  82 Swift files (13 App, 50 Core, 19 Renderer), reusing the 39 @3x PNGs in
  `Vice/M29Assets`.

### M28 update

- **Quality pass**: `M28Core.swift` adds `M28Version` (1.18.0, build 30),
  `M28ReleaseRules`, `M28MaterialRules`, `M28ShoreRules`, `M28LightingRules`,
  `M28LampRules`, `M28IdleRules`, `M28SnapshotCatalog` (174 shots) and
  `M28ChangelogRules`. Every fix lives in shared shaders, renderer, character
  builder, city meshes and M28 assets; the harness renders the same passes.
- **Characters**: one continuous swept torso-to-shoulder-to-arm surface per
  side with sloped shoulders, rounded deltoids, fitted sleeves and taper to
  the wrist; varied per-NPC idle poses (arm bend, wrist relax, foot forward,
  hip shift, torso and head turn); sculpted single-surface head with brow
  ridge, eye sockets, nose, cheekbones, jaw/chin and ears; clear eyes, upper
  lids, lashes, soft thin brows and skin-tone lips from the redrawn M28 face
  atlas (`Vice/M28Assets`, `M28FaceAtlasHigh` 2048x1024, `M28FaceAtlasLow`
  1024x512, `M28ClothAtlasHigh` 1024x1024, `M28ClothAtlasLow` 512x512); rounded neck and
  real folded collar; sharper layered hair; thicker tapered fingers.
- **Cars**: circular wheel wells cut visually into the body with a deep dark
  inner well, painted rolled lip and tyres seated inside the bodywork;
  smoother sedan, coupe and SUV/pickup bodies with curved shoulder/beltline,
  glasshouse with A/B/C pillars, bumpers, grille, lenses, mirrors, handles,
  center caps, creases and clearcoat.
- **Shoreline and skyline**: curved shared waterline in geometry and shader,
  smooth band-free sand (no world-atlas stripes), thin lacy foam edge, damp
  sand, calmer mid-water glint, stronger distance haze and 20 varied skyline
  silhouettes with dimmer, sparser windows.
- **Night**: softer, floored night shadows (no hard diagonal wedges), higher
  ambient, wider warm additive pools and a shared lamp-fill buffer that lights
  people and surfaces near lamps in both app and harness.
- **Tide Mart**: subtle additive glass pane pass on the front window and door
  leaf, slim mullions and frames, clear door handle, finished daytime front,
  and a round ribbed metal bin with a domed lid in place of both red boxes.
- **Sidewalk**: warm grey concrete with slab joints, stains, patches and
  aggregate instead of pale white paving.
- **Snapshot catalog**: 174 offscreen Metal pictures (1280x720): the first 172
  M27 shots unchanged under `m28_` ids plus 2 close-ups (character head and
  shoulders at 1.2 m, shoreline foam at ground level). CI builds the contact
  sheet and publishes `Vice_v1.18.0_screenshots.zip`.
- **Changelog and release**: `CHANGELOG.md` logs every v1.18.0 CI run and fix.
  `M28Version` defines 1.18.0 build 30; the workflow packages
  `Vice_v1.18.0.ipa` and `Vice_v1.18.0_screenshots.zip` under tag `v1.18.0`.
- **Self-test and CI**: M28 checks cover version, 174-shot catalog, first 172
  shot definitions, pair parity, M28 assets and hashes, shared-code guards and
  docs (77 Swift files).

### M27 update

- **Realism pass**: `M27Core.swift` adds `M27Version` (1.17.0, build 29),
  `M27ReleaseRules`, `M27MaterialRules`, `M27LightingRules`, `M27IdleRules`,
  `M27SnapshotCatalog` (172 shots) and `M27ChangelogRules`. Every fix lives
  in the shared shaders, renderer, character builder, city meshes and M27
  assets the iPhone app uses; the snapshot harness renders the same passes.
- **Characters**: natural proportions with tapered torso, sloped trapezius,
  tucked shoulders, fitted sleeves, real fingers and thumb, layered hair with
  hairline and fringe, neutral face geometry, and a relaxed natural idle
  stance in `CharacterRig.swift`. `Vice/M27Assets` holds a redrawn 4x2 face
  atlas (`M27FaceAtlasHigh` 2048x1024, `M27FaceAtlasLow` 1024x512) with almond
  eyes, iris, pupil and catchlight, soft brows, soft nose and thin skin-tone
  lips, plus a 2x2 cloth atlas (`M27ClothAtlasHigh` 1024x1024,
  `M27ClothAtlasLow` 512x512) for skin, cloth, hair and leather.
  Pedestrians in the harness use real skin palettes and idle poses.
- **Cars**: rebuilt sedan, coupe and pickup/SUV bodies with straighter sides,
  boxy sections, flat roof panels, upright A/B/C pillars, raked flat glass,
  dark rubber trim, chrome beltline, door lines and a cargo bed. Wheel arches
  are flush dark liners only: no paint flare or wedge geometry.
- **Palms**: bent ten-segment rachises, 14 long arching fronds and 6 upright
  centre fronds, 34 narrow curved leaflets per side, drooping tips, varied
  dark-to-yellow-green colour, six larger coconuts and a dead-frond skirt.
- **Night lighting**: flag-25 pools draw in a separate additive pass after
  opaque city, skinned and character draws, with smooth `pow(1 - r, 2.8)`
  falloff reaching zero at the edge and a warm tint; slight ambient and
  character fill lift.
- **Storefronts**: Tide Mart is a real 3D interior behind the window frame:
  tiled floor, lit walls, ceiling panels, five shelf rows with goods, centre
  gondola, drinks fridge, checkout counter, promo bin, interior OPEN sign and
  a glass door swung inward. Hydrant and ribbed bin stay.
- **Facades and skyline**: recessed window reveals, double mullions, sills,
  grime drips, floor bands, rain streaks and curtains; a 14-tower distant
  skyline with varied setbacks, crowns, spires, twin fins, beacons, window
  grids and distance haze.
- **Shoreline and ground**: wavy waterline, eased foam bands, calmer water
  normals, smooth band-free sand with a glossy wet-sand band, and warm grey
  concrete sidewalks and promenade.
- **Snapshot catalog**: 174 offscreen Metal pictures (1280x720): the first
  167 M26 shots unchanged under `m27_` ids, 3 new close-ups (natural crowd
  3 m, Tide Mart interior 2 m, night sidewalk pool check) and a separate
  daytime downtown Low/High pair. CI builds a contact sheet and publishes
  `Vice_v1.18.0_screenshots.zip`.
- **Changelog and release**: `CHANGELOG.md` logs every v1.17.0 CI run and fix.
  `Tools/check_changelog.py` gates the workflow. `M27Version` defines version
  1.17.0 build 29; the workflow checks Info.plist, packages
  `Vice_v1.18.0.ipa` and `Vice_v1.18.0_screenshots.zip`, and publishes both
  under tag `v1.17.0`.
- **Self-test and CI**: new M27 checks cover version and release rules, M27
  assets and hashes, material, lighting and idle rules, the 172-shot catalog,
  shared character, shader, mesh, renderer and harness hooks, project,
  workflow, README, engine map and changelog, plus every earlier check
  (77 Swift files).

### M26 update

- **Realism pass**: `M26Core.swift` adds `M26Version`, `M26ReleaseRules`,
  `M26MaterialRules`, `M26LightingRules`, `M26SnapshotCatalog` (167 shots) and
  `M26ChangelogRules`. Every fix lives in the shared shaders, renderer,
  character builder, city meshes and M26 assets the iPhone app uses, and the
  snapshot harness renders through the same passes.
- **Faces and characters**: `Tools/generate_m26_assets.py` draws a new 4x2
  face atlas (`Vice/M26Assets`, High 1024x512, Low 512x256) with white sclera,
  dark iris and pupil, upper lid line, brows, shaded nose bridge with nostrils,
  defined lips and warm cheek/jaw shading. `M9Skinning.swift` adds brow ridge,
  cheekbones, nose and lip geometry, inner ears, layered hair with a hairline,
  sideburns and quiff, hands with a finger block and thumb, tapered forearms,
  detailed shoes, waist shaping and clothing collar, pocket and seam detail;
  male shoulders are wider and skin tones are warmer.
- **Sky and night lighting**: soft warm sun halo, horizon haze, stronger stars
  and a warm night city glow; stronger cool blue night ambient; warmer, stronger
  streetlight pools; emissive caps keep storefronts, shop signs, lit windows,
  sign atlas and lamps/headlights below white clip.
- **Ground and water**: warm grey sidewalks about 20-25% darker with stains,
  repair patches and deeper expansion joints; darker, less blue night roads;
  sand dune undulation, footprints, ripples and a dark wet shoreline band;
  shallow turquoise water near shore, an animated white foam edge, wave normal
  detail and golden-hour sun glitter.
- **Cars, palms and city**: upright squared car fronts, body-colour grille
  surrounds with slats, hood creases, flush clear headlight lenses over dark
  housings with projectors, larger wheel wells, black rubber tyres with
  sidewall rings and machined five-spoke alloys; palms with nine ringed trunk
  segments, eighteen arching fronds, dense leaflets, five coconuts and a dead
  brown skirt; facades with varied stucco/concrete/stone walls, recessed
  window reveals, mullions, balconies with railings, grime streaks, parapet
  caps, roofline variation and a distant skyline backdrop; trimmed and dimmed
  storefront signs and doorways; ribbed weathered bins; matte cast-iron
  hydrants with bolts and paint wear.
- **Snapshot catalog**: 167 offscreen Metal pictures (1280x720): all 161 M25
  shots with unchanged cameras, times and groups under `m26_` ids, plus 6 new
  close-ups (character full body 2.5 m, car side 4 m, palm crown 3 m, night
  shopfront with interior, shoreline water edge, downtown facade 5 m). CI
  builds a contact sheet and publishes `Vice_v1.16.0_screenshots.zip`.
- **Changelog and release**: `CHANGELOG.md` logs every v1.16.0 CI run and fix.
  `Tools/check_changelog.py` gates the workflow. `M26Version` defines version
  1.16.0 build 28; the workflow checks Info.plist, packages
  `Vice_v1.16.0.ipa` and `Vice_v1.16.0_screenshots.zip`, and publishes both
  under tag `v1.16.0`.
- **Self-test and CI**: new M26 checks cover version and release rules, face
  atlas assets and hashes, material and lighting rules, emissive caps, the
  167-shot catalog, shared character, shader, mesh, renderer and harness
  hooks, project, workflow, README, engine map and changelog, plus every
  earlier check (75 Swift files).

### M25 update

- **Visual polish pass**: `M25Core.swift` adds `M25Version`,
  `M25ReleaseRules`, `M25MaterialRules`, `M25LightingRules`, `M25CloudRules`,
  `M25SnapshotCatalog` (161 shots) and `M25ChangelogRules`. Every fix lives in
  the shared shaders, renderer, character builder and city meshes the iPhone
  app uses, and the snapshot harness renders through the same passes.
- **Ground artifacts**: flat disc and quad light pools are replaced by one
  soft radial additive quad (flag 25) that the fragment shader discards in
  daylight; the black contact-shadow quad and decal patches are retired. The
  convenience-store wall is darkened and every shop shell gets a finished rear
  facade.
- **Pedestrians**: `M9Skinning.swift` is now one shared skinned character
  builder used by both the app and the harness. It adds a connected neck,
  human proportions, a face atlas (eyes, nose, mouth), hair on the skull,
  shoulders, elbows, hands, clothing folds and seams, and keeps the existing
  rig and animations.
- **Signs**: a new 4x4 clean sign atlas (one word or logo per cell) and a 4x2
  face atlas are generated by `Tools/generate_m25_assets.py`. Sign UVs are
  clamped inside their cell, sampled with mipmaps and 8x anisotropic filtering,
  and the sign emissive is lowered so text stays readable at night.
- **Speckle and noise**: 8x anisotropic filtering, mipmaps, softer M22/M23
  source maps, a corrected normal scale, gated car-paint flake, calmer metal
  roughness and reflections confined to wet streets, ocean and storefront
  glass remove white sparkle on poles, bins, chrome and glass.
- **Cars**: modern sedan, SUV, pickup and convertible proportions with rounded
  shells, wheel arches, dark glass greenhouses with pillars, integrated lamps,
  normal paint and subtle chrome.
- **Clouds**: the probe sky shot showed the procedural layer read as
  translucent cards, so the cloud layer is removed and the dome stays a clean
  blue gradient with sun, moon, stars and haze only (`M25CloudRules.enabled =
  false`).
- **Palms**: feathered fronds with many narrow drooping leaflets, a fuller
  crown, and textured trunks with rings and a base flare.
- **Night bloom**: higher bloom threshold (1.20), fewer bloom mips (3 Low, 4
  High), a lower composite weight, smaller lamp lenses and moderate lamp
  emissive keep halos tight and lit text readable.
- **Ground and facades**: warmer, less uniform sidewalks with subtle joints
  and per-tile variation; sand uses fbm dune ripples instead of horizontal
  banding; purple neon fins are replaced by stone pilasters, cornices, awnings
  and ground-floor restaurant fronts.
- **Snapshot catalog**: 161 offscreen Metal pictures (1280x720): the 154 M24
  shots plus 7 new close-ups (character face at 1.5 m, car front 3/4 at 3 m,
  readable night sign, trash bin, hydrant, sidewalk artifact check, sky).
  CI builds a contact sheet and publishes `Vice_v1.15.0_screenshots.zip`.
- **Changelog and release**: `CHANGELOG.md` logs every v1.15.0 CI run and fix.
  `Tools/check_changelog.py` gates the workflow. `M25Version` defines version
  1.15.0 build 27; the workflow checks Info.plist, packages
  `Vice_v1.15.0.ipa` and `Vice_v1.15.0_screenshots.zip`, and publishes both
  under tag `v1.15.0`.
- **Self-test and CI**: new M25 checks cover version and release rules,
  material flags 25/28/13, lighting and bloom, cloud rules, the 161-shot
  catalog, the shared character builder, shader, renderer, mesh and harness
  hooks, project, workflow, README, engine map and changelog, plus every
  earlier check (74 Swift files).

### M24 update

- **Visual fidelity pass**: `M24Core.swift` adds `M24Version`,
  `M24ReleaseRules`, `M24FogRules`, `M24CloudRules`, `M24MaterialRules`,
  `M24LightingRules`, `M24SnapshotCatalog` and `M24ChangelogRules`. All 11
  flaws from the v1.13.0 screenshots are fixed in the shared shaders, renderer
  and city meshes the iPhone app uses, and the snapshot harness renders
  through the same passes.
- **Ground**: one material cell per surface. Dark worn asphalt roads,
  concrete/tan terrazzo sidewalks, warm beige sand, pale stone promenade
  pavers and a courtyard lawn (flag 23) never sample the 16-cell world atlas;
  emissive lamps, neon pools and lit windows are excluded from the world atlas
  too.
- **Fog and clouds**: fog density is cut to 0.00055 by day (0.0010 night,
  0.0012 rain, 0.85 Low tier scale) and starts at 28 m, so the foreground
  stays crisp and only the far skyline softens; golden hour and night colours
  follow `M24FogRules`. Clouds are soft domain-warped fbm with no hard
  rectangular patches.
- **Buildings, palms and cars**: PBR stucco, concrete and stone facades with
  grime, darker shaded sides, framed reflective windows and ground-floor
  storefronts; green leaflet palm fronds and bark-panel trunks; darker rich
  clearcoat car paints, dark glass, warm headlight and red taillight lenses,
  wheels and contact shadows.
- **Night and shadows**: bloom on streetlights, neon, headlights, taillights
  and lit shop windows; softer warm lamp pools; lit building windows; stronger
  SSAO (radius 0.85, intensity 1.55, 10/14/20 samples by tier) that also
  darkens direct light softly, plus base contact AO and stronger contact
  shadows.
- **Snapshot catalog**: 154 offscreen Metal pictures (1280x720): 108 grid
  shots (12 districts x 9 times, closer cameras), 9 material close-ups, 8
  debug views (shadows, SSAO, bloom, reflections, environment reflections,
  fog, ACES, Low vs High split), 16 Low/High pair shots (8 pairs), 5 collision
  shots and 8 close cameras (building, car at 5 m, shop front, crowd at 3 m,
  lamppost and bench at 2 m, palm, night street, storefront). CI builds a
  contact sheet and publishes `Vice_v1.14.0_screenshots.zip`.
- **Changelog and release**: `CHANGELOG.md` logs every v1.14.0 CI run and fix.
  `Tools/check_changelog.py` gates the workflow. `M24Version` defines version
  1.14.0 build 26; the workflow checks Info.plist, packages
  `Vice_v1.14.0.ipa` and `Vice_v1.14.0_screenshots.zip`, and publishes both
  under tag `v1.14.0`.
- **Self-test and CI**: new M24 checks cover version and release rules, fog,
  clouds, ground mapping, emissive exclusion, lighting, the 154-shot catalog,
  shader, renderer, mesh and harness hooks, project, workflow, README, engine
  map and changelog, plus every earlier check (73 Swift files).

### M23 update

- **Full PBR materials**: `M23Core.swift` adds `M23MaterialRules` and
  `M23AssetCatalog`. ORM packing is AO in R, roughness in G and metallic in B.
  A 16-cell world material atlas (stucco, painted and rough concrete, stone,
  terrazzo, wood, painted and corrugated metal, roof tile, asphalt patch,
  sand, palm bark, palm frond, fabric, leather, painted trim) covers world
  surfaces; road, sidewalk, car paint and atlas surfaces get dedicated ORM
  maps; props get normal and ORM maps; characters get a 4-cell skin/cloth/
  hair/leather albedo, normal and ORM atlas.
- **Original M23 source maps**: `Tools/generate_m23_assets.py` builds 21
  original PNG maps (world albedo/normal/ORM at 2048 High/Ultra, 1024 Medium
  and 512 Low; road, sidewalk, atlas, prop and character maps at 1024/512).
  `Tools/cook_m23_assets.py` cooks ASTC 4x4 KTX/PVR in CI with source PNG
  fallback. `Vice/M23Assets/manifest.json` and `provenance.json` record the
  maps and originality rules. Total world texture bytes stay inside the
  existing 24/40/64/80 MB Low/Medium/High/Ultra budgets.
- **ACES, bloom, SSAO and fog**: `Shaders.metal` splits direct and indirect
  light into separate HDR attachments. SSAO is multi-scale (24 samples High/
  Ultra, 16 Medium, 12 Low) and darkens indirect light only. ACES Filmic tone
  mapping replaces the stacked M21 curve, with a controlled grade and
  highlight rolloff. Bloom threshold and intensity, height fog density and
  colour, and a warm sun-scatter lobe follow the M23 lighting rules for day,
  golden hour, night and rain.
- **Runtime sky environment and split-sum IBL**: `M23Environment.swift`
  captures the current sky into a mipmapped cubemap (128 High/Ultra, 64
  Medium, 32 Low) before the scene pass. The mesh shader uses it for diffuse
  irradiance and prefiltered specular IBL; glass, clearcoat and the reflection
  kernels use the same cubemap instead of the old analytic gradient.
- **Offscreen test pictures**: `Tools/M23Snapshots` renders 108 offscreen
  Metal pictures (1280x720) covering 12 districts, 9 times of day including
  golden hour, night and night rain, cars, crowds, shoreline, props and
  collisions, storefronts and signs. `M23SnapshotCatalog` validates the
  catalog in the self-test; CI builds a contact sheet and publishes
  `Vice_v1.13.0_screenshots.zip`.
- **Changelog and release**: `CHANGELOG.md` backfills v1.0.0 to v1.12.0 and
  logs every v1.13.0 CI run and fix. `Tools/check_changelog.py` gates the
  workflow. `M23Version` defines version 1.13.0 build 25; the workflow checks
  Info.plist, packages `Vice_v1.13.0.ipa` and
  `Vice_v1.13.0_screenshots.zip`, and publishes both under tag `v1.13.0`.
- **Self-test and CI**: new M23 checks cover version and release rules,
  `M23Uniforms` stride 64, ORM packing, sRGB/linear rules, atlas cells,
  texture budgets, material routing, golden-hour and fog rules, ACES tone
  mapping, AO on indirect light, split-sum BRDF, environment sizes, SSAO
  samples, the 108-shot catalog, changelog validation, the asset manifest,
  shader and renderer hooks, and the snapshot harness, plus every earlier
  check (72 Swift files).

### M22 update

- **Update stepping and thermal smarts**: `M22Core.swift` adds `M22UpdateRules`
  with Low 30/60/100 m, Medium 35/72/125 m and High/Ultra 40/85/150 m update
  ranges. Near actors update every frame, mid actors every 2 frames with 2x
  accumulated dt, far actors every 4 frames with 4x dt, and actors beyond the
  far range sleep. Actors within 18 m of the player wake to near, and parked
  cars sleep. `CarWorld.updateTraffic` and `PedestrianWorld.update` accept
  optional update-frame and quality arguments so old callers keep full rate.
- **Culling, chunk walk and LOD**: the renderer walks loaded chunks in a fixed
  8x8 grid through `CityStreamer.forEachLoadedChunk`, without per-frame
  `cityStreamer.instances()` or sorted instance keys. `M22Frustum` tests chunk
  AABBs and small props against six view-projection planes, with distance caps
  and per-quality prop/foam limits. `M22LodRules` switches palms, lamps,
  benches, bins, bollards, lifeguard towers and far car bodies to lighter
  meshes at Low 28/55 m, Medium 34/68 m and High/Ultra 45/95 m with
  hysteresis.
- **Pooling**: reusable pedestrian candidate storage, fixed-slot `M22Pool`
  rules, a deterministic prototype iteration order and parked-car draw caps
  (16 Low, 26 Medium, 36 High/Ultra) remove per-frame churn.
- **City life props and solid collision**: 23 appended prototypes add LOD
  copies plus palms, promenade globe lamps, city street lamps, benches, bins,
  bollards, a sea wall, lifeguard towers, dune grass, rocks, buoys, beach
  showers and shore foam strips. `CityChunkSpec.propColliders` carries solid
  collision boxes for street furniture and the sea wall; `CityCollisionWorld`
  and `CityStreamer` combine them with building colliders, and M20 pedestrian
  steering includes the new footprints. Roads, crosswalks, bus stops, shop
  doors and sidewalks stay passable.
- **Original M22 prop atlas**: two procedural Pillow atlases (1024 High, 512
  Low/Medium) with 8 cells live in `Vice/M22Assets/source` with `manifest.json`
  and `provenance.json`. `Tools/generate_m22_assets.py` rebuilds them and
  `Tools/cook_m22_assets.py` cooks ASTC 4x4 KTX/PVR in CI with PNG fallback.
  Material flag 22 samples the atlas on fragment texture slot 12. Total world
  texture budgets stay inside 64 MB High and 24 MB Low; the IPA target is
  80 MB and the hard cap is 150 MB.
- **Size and release**: `M22Version` in `M22Core.swift` defines version 1.12.0
  build 24 and release rules. `Info.plist` reads 1.12.0 build 24, the workflow
  checks both values, packages `Vice_v1.12.0.ipa` and publishes it under tag
  `v1.12.0`.
- **Self-test and CI**: new M22 checks cover update tiers, cadence, promotion
  and accumulated dt, frustum and distance culling, LOD thresholds,
  hysteresis and vertex counts, the fixed-slot pool, prop placement counts,
  clear lanes, sea wall and furniture collision, parked-spot count and
  spacing, atlas cells, budgets, asset manifest and provenance, source hooks,
  shader slot 12 and release metadata, plus every earlier check (72 Swift
  files).

### M21 update

- **Lighting and colour**: `M21Core.swift` adds golden-hour light rules,
cool sky fill and warm ground bounce, stronger shadow contrast, night glow
for neon, shop windows, headlights and brake lights, and a filmic tone map
with deep blacks and protected saturation. Low and High both use the same
look; Low keeps lighter shadow maps and bloom, High keeps the M19 ray-traced
reflections and mask bits.
- **Original Marisol PNG and PBR assets**: 45 original source PNGs live in
`Vice/M21Assets/source` with `manifest.json` and
`docs/ASSET_PROVENANCE.md`. They cover a new 2048 px world atlas, storefronts,
posters, billboards, licence plates, 15 phone/UI icons, minimap art, a phone
wallpaper, road and sidewalk PBR sets and a car paint flake map. All names
are invented Marisol names; no real brands, logos or characters are used.
- **Texture pipeline**: `M21TextureLibrary.swift` loads textures with
`MTKTextureLoader`, sRGB for colour and emissive maps, linear for normal and
roughness maps, generated mipmaps and private GPU storage. `Tools/cook_m21_assets.py`
cooks ASTC KTX/PVR files in CI and keeps the source PNG as fallback. The world
texture budget is 24 MB on Low, 40 MB on Medium, 64 MB on High and 80 MB on
Ultra; the IPA target is 80 MB and the hard cap is 150 MB.
- **UI integration**: the HUD cash, bank, health, armour and weapon chips
load the 15 Marisol icons from `M21Assets/source`; the phone uses the Marisol
wallpaper behind its tabs and the tab icons, and both minimaps draw the
Marisol city map under their live roads and markers. Storefronts, posters,
billboards, plates and signs ride on the M21 world atlas.
- **Vehicles and street materials**: car paint gains a clearcoat layer and
flake normal/roughness map. Wheels spin and steer, brake lights and
headlights gain night glow and longer beams, and worn road, curb, sidewalk,
crosswalk and lane-marking maps replace flat colour. Wet-road reflection
mask bit 1 and High ray-traced reflections stay intact.
- **Size and release**: `M21Version` in `M21Core.swift` defines version 1.11.0
build 23 and release rules. `Info.plist` reads 1.11.0 build 23, the workflow
checks both values, packages `Vice_v1.11.0.ipa` and publishes it under tag
`v1.11.0` (kept as the v1.11.0 release history; v1.12.0 is current).
- **Self-test and CI**: new M21 checks cover lighting, tone mapping, fill and
bounce, asset names, manifest and provenance, PNG headers, sRGB and mipmap
rules, texture budgets, loader source hooks, shader and renderer wiring,
vehicle clearcoat, wheel spin and steer, brake and headlight glow, street
materials, project and workflow metadata and the README release names, plus
every earlier check and the M13.1 layout source-order check (72 Swift files).

### M20 update (kept)

- **Crowd states and motion traits**: `M20Core.swift` adds six crowd states
  (ambient stroll, idle street life, notice, avoid dodge, panic flee, hit
  stagger) and per-person motion traits (walk speed, stride cadence, turn
  rate, reaction delay, boldness). Notice, jog and avoid blends ease in and
  out smoothly; idle people look around and glance up from their phones.
- **Personal-space steering**: walkers keep a 0.58 m personal space, stay
  inside their promenade, sidewalk, foot-patrol and crosswalk lanes, and steer
  around benches, bins, hydrants, signs, bus stops, traffic lights and cars.
  Seated people and bus waiters hold their spots. The 48-ped pool and every
  role count stay unchanged.
- **Body profiles and cloth tints**: every pedestrian owns gentle shoulder,
  hip, torso, arm, leg and head proportions solved in local bone space with
  feet still planted. Twelve subtle cloth tints vary outfit colour per person;
  police keep their uniform colour. Skin, hair and shoes keep their archetype
  colour and pose blends stay smooth.
- **Size and release**: `M20Version` in `M20Core.swift` defines version 1.10.0
  build 22 and release rules. `Info.plist` reads 1.10.0 build 22, the workflow
  checks both values, packages `Vice_v1.10.0.ipa` and publishes it under tag
  `v1.10.0`.
- **Self-test and CI**: new M20 checks cover crowd states, motion traits,
  notice blends, personal-space steering, lane bounds, prop and car avoidance,
  body profiles, cloth tints, shader and renderer tint wiring, project and
  workflow metadata and the README release names, plus every earlier check
  and the M13.1 layout source-order check.

### M19 update (kept)

- **Engine map and hook locks**: `docs/ARCHITECTURE_MAP.md` maps all 72 Swift files,
  25 shader functions, 9 passes, uniform strides, material flags and 29
  UIView classes. `M19Core.swift` locks six gameplay hooks (driving, enter and
  exit, on-foot, combat, minimap, wanted) with real Core rules.
- **Masked quarter-res reflections**: the scene pass writes a second R8 mask
  attachment for wet road and puddles, ocean, car clearcoat, glass and key
  storefronts. High and Ultra trace only masked pixels at quarter resolution
  with one ray per masked pixel, cheap environment on misses and atomic ray
  counters logged once per second. Low runs a real cubemap fallback at quarter
  resolution with a 2x2 box denoise and 0.55 frame strength. Medium and the
  SSR fallback stay at half resolution.
- **Zero shader stalls**: both SDR and EDR tone-map pipelines compile at init
  and only swap on format change. Shadow maps and atlases are cached for all
  four tiers at init; target sets are cached per quality and size on the first
  frame. The first frame warms the reflection pipelines before the loading
  overlay can dismiss. Memory pressure keeps only the active tier.
- **Debug toggle and HUD cleanup**: raw renderer text (SDR, REFL, EDR
  headroom, timings, HW RT, chunks, memory) sits behind a DEBUG INFO switch
  that defaults off in both graphics screens. The normal HUD and status line
  show plain text only, and quality summaries are plain by default. The
  hidden legacy stats panel becomes the opt-in debug panel; the performance
  overlay needs both switches on. `M19HUDTokens` applies 4/8 pt spacing,
  stronger borders and text contrast to touch controls, glass cards, overlays
  and the minimap (1.8 pt border, 1.2 arrow scale, 10 pt north marker).
- **Size and release**: `M19Core.swift` defines version 1.9.0 build 21,
  release rules and the M19 reflection, debug and HUD rules. `Info.plist`
  reads 1.9.0 build 21, the workflow checks both values, packages
  `Vice_v1.9.0.ipa` and publishes it under tag `v1.9.0`.
- **Self-test and CI**: new M19 checks cover the engine map, gameplay hooks,
  reflection rules, shader and renderer source, debug toggle, plain text,
  HUD tokens, project and workflow metadata and the README release names,
  plus all 3,247 earlier checks and the M13.1 layout source-order check.

### M18 update (kept)

- **Player-eye review**: the old debug title card stays hidden, so the cash
  block, wanted stars and minimap own the top-left corner on every phone; the
  hidden panel also skips its per-frame string work. Phone tab icons are
  thumbnailed to 16 pt instead of decoding full 256 px PNGs on 30 pt buttons.
  Phone map legends are shorter (`SAFEHOUSE · OWNED`, `GARAGE · OWNED · N
  STORED`) and draw in a clipped rect with tail truncation. One bottom note
  shows either the map tip or the rival coupe notice, never both on top of
  each other. The weapon chip hides while driving or down and drops its
  hidden state label and per-frame array. Mission lines use a 46 character
  compact limit below 340 pt and keep the timer, and the panel caches its
  line per title, objective and timer second. The loading tip and first-run
  card now explain fighting, Palms Hardware weapons and the PHONE, and
  dismissing the card posts the first-job hint once.
- **Performance review**: `Renderer` reuses per-frame storage for driver and
  police obstacles (`CarWorld.appendObstacles` and
  `PoliceWorld.appendObstacles`), crowd vehicle copies, city instance draw
  groups and their inner matrix arrays, skinned draw groups, and shadow
  cascade resolutions. Memory pressure clears these buffers and the skinned
  palette buffers. Low, Medium and High keep every M15/M16 atlas, crowd,
  effect and post-processing cap.
- **Size and release**: `M18Core.swift` defines version 1.8.0 build 20,
  release name and size rules, the review rules and the performance cap
  checks. `Info.plist` reads 1.8.0 build 20, the workflow checks both values,
  packages `Vice_v1.8.0.ipa` and publishes it under tag `v1.8.0`.
- **Self-test and CI**: new M18 checks cover the version and release rules,
  historical M17 constants, compact mission text and timer, weapon chip
  visibility, phone legends and bottom note, first-minute copy, M16 tier
  budgets, reusable obstacle and renderer buffers, memory pressure clearing,
  Info.plist, project and workflow metadata, and the README release names,
  plus all 3,192 earlier checks and the M13.1 layout source-order check.

### M17 update (kept)

- **Buildings and skyline**: `M17Core.swift` defines the M17 facade catalog,
  sky look rules, small-screen layout thresholds and bug-fix invariants.
  Building meshes keep their window grids, frames, reflective glass,
  balconies, ledges, cornices, storefront awnings, doors, roof parapets,
  water towers and AC units, and add roll-down metal shutters with slats,
  modern metal sills and lintels, extra roof AC units and parapet coping.
  Ground level gains damp grime bands, grime streaks, jagged cracks and
  patched concrete on the plinth and free wall strips. Two new stepped tower
  prototypes (indices 288 and 289, 290 shared prototypes total) give every
  downtown lot three narrowing tiers, window grids with lit night panes,
  ledges, neon belts, a tiered crown, water tower and AC units. Outer
  districts keep the existing varied prototypes, sign words and original
  style with no real brands.
- **Sky and weather**: the sky shader drifts clouds more slowly with a
  sun-lit rim and twilight tint, adds a warm dawn/dusk colour band driven by
  sun elevation, widens the sun glow and low horizon glow, hides stars under
  cloud or rain so they show only on clear nights, and varies distance haze
  by time of day and weather. Rain darkens wet asphalt further and raises
  lamp, neon and lit-window glow through the M17 glow uniform. The weather
  cycle and the Low and Medium quality caps stay unchanged.
- **Bug sweep**: the graphics overlay and phone graphics tab scroll inside
  capped cards so controls no longer clip on short or narrow screens; police
  respawn clears stale shots, cooldowns and the lingering BUSTED flash; respawn,
  save reset and street placement release any driven car and zero all car and
  hold inputs; a downed player cannot finish climbing into a car; entering or
  leaving a car resets inputs, cancels a stuck reload and clears melee state;
  the exit door close cue plays after the door timer instead of on the same
  frame as the open cue; `resetInputs()` clears held horn, handbrake, car
  toggle and pending exit; and closing the phone or leaving the settings tab
  disarms a pending CONFIRM RESET. Every fix has a self-test check.
- **Self-test and CI**: new M17 checks cover version 1.7.0 build 19, prototype
  and city placement, facade features, ground wear and roof details, lit
  windows, stepped tier geometry, sky and weather factors, Low/Medium weather
  caps, layout rules, respawn/car/audio/reset invariants and source-order
  integration, plus every M1 to M16 check (all 3,129 earlier checks preserved)
  and the M13.1 layout source-order check.

### M16 update (kept)

- **Character animation**: `M16Core.swift` adds a catalog of 19 clips and
  clean blend channels on top of the M9 16-joint rig: idle weight shifts and
  looking around, walk, jog and sprint arm swing, strafing left and right,
  separate pistol and shotgun aim stances, recoil, hit flinch, fall and get
  up, sitting and leaning, crouch, a phone-call pose and an idle-on-phone
  pose. Pedestrians now step back from speeding cars, turn their heads toward
  the player, dodge away from a fight and blend into a flee pose after
  gunfire. The rig stays inside the M9 16-joint, 16-part and per-style
  vertex, index and skinned-instance budgets.
- **Cars and driving feel**: front wheels now steer visibly around the
  vertical axle while all wheels spin, bodies roll and pitch under turning
  and braking, brake lights glow and reverse lamps switch on, indicators blink
  on turns, a short exhaust puff appears on start and throttle, the driver door
  swings open while entering and closing after exit, and the engine adds a
  tiny bounded idle shake that fades once moving.
- **Street life**: `M16AmbientCatalog` places pooled, capped ambient actors on
  four promenade benches, eight beach chairs and two street performers near
  the start. Traffic keeps obeying stop lights and queues through
  `M16TrafficLifeRules`, and parked cars now draw from district pools for
  beach, downtown, residential and industrial streets while spot zero stays
  the coupe beside the player start.
- **Performance guard**: mipmaps stay on, Low and Medium use smaller atlas
  sizes, `M16PerformanceGuard` caps atlas bytes and app memory and scales
  motion blur, bloom and camera shake down by tier. Motion blur, bloom and
  camera shake now have switches in both the graphics overlay and the phone
  graphics tab. Per-tier caps limit ambient set pieces, animated characters
  and car effects.
- **Self-test and CI**: new M16 checks cover the version and release names,
  animation catalog, rig budget, solved poses and blends, crowd reaction
  rules, PedestrianWorld reactions, wheel, lamp, door, exhaust and shake
  rules, district parked cars, traffic-light and queue rules, ambient
  placements and caps, atlas and memory budgets, effect switches and settings
  round-trip, plus every M1 to M15 check and the M13.1 layout source-order
  check.

### M15 update (kept)

- **HUD rework**: money and bank now share one tidy block with PNG icons;
  health and armour are slim bars that brighten and pulse only when they
  change, then fade back; the weapon chip shows a PNG weapon icon, weapon name
  and ammo in a compact card next to the fire buttons; wanted stars are crisp
  vector shapes that pulse briefly when a star is gained or lost; the minimap
  is larger with road edges, centre lines, car/police/mission blips, a
  shadowed player arrow and a north marker; mission text is one short line
  that fades in and out. `M15HUDLayout` computes safe-area-aware sizes and
  insets for small, notched and regular phones, moves the minimap and money
  block to the opposite safe edge from the fire buttons (mirrored for
  left-handed layout), and keeps every HUD block clear of the touch controls.
  Phone settings add a **HUD OPACITY** slider (0.35 to 1.0) and a **MINIMAL
  HUD** toggle, with PNG icons on the phone tabs.
- **PNG assets**: `Tools/generate_m15_assets.py` draws a 2048x2048 world atlas
  of 24 named 512x256 cells (shop signs, billboards, posters, street signs,
  road markings, licence plates, vending and ATM fronts) with wear and dirt
  variation and the game's own block font, plus 15 256 px HUD and phone icons.
  Low, Medium and High/Ultra use 512, 1024 and 2048 atlas variants, textures
  load with the mipmap chain on, and each quality tier has a strict
  `M15AssetCatalog` texture memory budget that keeps the app far below 1 GB.
  Eight new atlas-textured props (prototypes 280...287) use 2:1 UV-mapped
  quads with material flag 20, placed per chunk with a cap of 13.
- **More realism**: skin wrap and cloth sheen are stronger, car paint,
  glass and tyre shading are sharper, contact shadows gain a second layer,
  sky, sun and horizon tint shift naturally from cool midday to warm dawn/dusk
  and dimmer blue night, lamps bloom more at night, a small bounded camera
  shake and speed-driven motion blur add feel at speed, and walking, viewmodel
  bob and camera smoothing are calmer.
- **Slower wanted levels**: `M15WantedRules` raises the heat needed per star to
  `140, 340, 600, 940, 1360, 1900`, adds a 6 second cooldown before another
  star can be gained (banked heat pays out one star per window), cuts minor
  crime heat to 14 to 24 (a car bump needs six to reach one star, one punch
  or pedestrian bump gives 20) while kills stay at 360 to 500, and starts heat
  decay after 1.8 seconds out of police sight at 50 heat per second, faster
  when off-road, inside a building or laying low. Six wanted levels stay, and
  roadblocks, spike strips, boxing cars, police shooters and the helicopter
  keep their high-star response. `PoliceWorld` routes the new gameplay calls
  through the M15 methods while the older methods stay intact for old checks.
- **Self-test and CI**: the self-test now checks the M15 version and release
  names, HUD policy, layout rectangles and touch-control clearance on six
  screen/hand configurations, wanted thresholds, cooldowns, minor-crime heat,
  decay rates and decay multipliers, atlas cells, UV aspect, mip memory
  budgets, generated imagesets, prop geometry and placement caps, look rules
  and the HUD settings store, on top of every M1 to M14 check and the M13.1
  layout source-order check.

### M14 look pass (kept)

- **Player view and hands**: `M14PlayerView` draws first-person leather gloves,
  jacket sleeves and the held pistol or shotgun, driven by `M14ViewModelAnimator`.
  It has sway, walk/sprint bob, recoil kick, reload motion (magazine drop / pump
  slide) and lowers the weapon while sprinting. `M14CameraRig` widens the
  over-the-shoulder offset, adds shoulder swap (`SWAP` button), wall collision,
  eye and distance smoothing, and FOV that widens slightly with speed and narrows
  while aiming.
- **Character quality**: `CharacterAnimationState` adds gun-hold and crouch
  blends driven from weapon and aim state; worker, tourist and athlete hats, a
  front placket, collar, waist, sleeve and trouser cuffs add cloth seams. The
  shader now gives skin a soft wrap and warm rim, cloth a woven pattern and seam
  lines, hair strand sheen and shoes a light polish.
- **World density and materials**: new appended prototypes (269...279) add
  parking meters, trash bags, newspaper boxes, planters, traffic cones, road
  work signs, beach umbrellas, beach chairs, satellite dishes and rooftop HVAC
  units, plus a contact-shadow quad. They are placed per chunk with caps and
  distance culling. Shop signs now read full names in the original block font:
  LUNA BOUTIQUE, PALMS HARDWARE, TIDE MART and MARISOL GARAGE. Existing palms
  keep their wind-swaying fronds; road decals, drains, manholes, patches, tar
  seams and parked cars stay in place.
- **Light and colour**: graded sky with a warm horizon band, time-of-day colour
  grade, film-camera tone curve, stronger wet-street and ocean reflection
  weight on High, a distant horizon haze band, warm pools under every street
  lamp and in front of the shops, contact shadows under cars and people, and
  slightly stronger subtle bloom and film grain. Low and Medium still run.
- **Performance guard**: `M14PropCatalog` caps every prop kind per frame
  (192 new props and 48 contact shadows per frame, 64 per prototype), limits
  street placements to 34 and rooftop placements to 10 per chunk, culls by
  distance and keeps the IPA far below 1 GB. The self-test checks the new prop,
  material and camera systems and their caps.

The v1.3.1 layout rule still applies: every new view is added to its parent
before any constraint mentions it, and all constraint activation goes through
`viceActivateConstraints` in `Vice/App/LayoutSafety.swift`.

### v1.3.1 launch crash fix (kept)

- `GameViewController.configureHierarchy()` adds every subview to `view` before
  any configure step activates constraints.
- `viceActivateConstraints` checks that both constraint items share a common
  ancestor; a bad constraint is logged to the `Layout` category and skipped.
- The self-test parses `GameViewController.swift` and fails if a view is
  constrained before its `addSubview` appears.

The sections below describe the original M1 renderer showcase and are kept for
history.

On screen:

- A procedural coastal diorama: four original art-deco hotels with neon trim,
  an art-deco beacon, palms, and street lamps on a tiled ground plane.
- Cascaded shadow maps: 3 cascades (2 on Low), frustum-slice fit, half-extent
  quantization, light-space texel snapping, 3x3 PCF, normal offset, and
  slope-scaled depth bias.
- Half-resolution compute SSAO with a depth-aware bilateral blur and tunable
  radius and intensity.
- HDR bloom: 13-tap prefiltered downsample chain and 9-tap tent upsample chain,
  with a threshold control.
- Auto exposure: 64x64 log-luminance reduction with exponential eye adaptation.
- EDR output (`RGBA16F`, extended linear Display P3) when the display reports
  headroom, with ACES tone mapping kept as the SDR fallback.
- Three sky/time presets (Sunset, Dusk, Night), each with its own key light
  colour, rim light, fog colour and density, sky gradient, stars, bloom, and
  exposure key.
- Per-pass CPU and GPU timings on the HUD and in the `Frame` log, plus a
  Graphics screen (bottom-right **GRAPHICS** button) with Low / Medium / High /
  Ultra quality, sky preset, debug view (Off, Shadows, SSAO, Bloom), SSAO
  radius, SSAO intensity, and bloom threshold. Choices save in `UserDefaults`
  and apply live.

GPU per-pass timings use `MTLCounterSampleBuffer` timestamps when the GPU
supports them; otherwise the HUD and log show CPU encode times and say so. High
is the default quality tier.

The city, driving, touch controls, traffic, police, missions, and audio are
planned in [docs/PLAN.md](docs/PLAN.md).

## Requirements

- Xcode 26 with the iOS SDK (the project targets iOS 18.0).
- An iPhone 15 Pro or newer for the intended quality tier.
- No third-party packages or package manager are used.

## Build in Xcode

1. Run `python3 Tools/make_icon.py` once to draw the app icon.
2. Open `Vice.xcodeproj`.
3. Select your iPhone as the run destination.
4. Choose your Apple ID team under Signing & Capabilities if Xcode asks.
5. Run.

The app icon is generated by a dependency-free Python script into
`Vice/Assets.xcassets/AppIcon.appiconset/AppIcon1024.png`. The PNG is ignored by
git and drawn by CI before each build, so the repository stays text-only.
Redraw it at any time with:

```sh
python3 Tools/make_icon.py
```

Command-line unsigned build:

```sh
xcodebuild -project Vice.xcodeproj -scheme Vice \
  -configuration Release -sdk iphoneos \
  -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
```

## CI and install

`.github/workflows/build-ipa.yml` runs on every push and on manual dispatch. It
draws the app icon with `Tools/make_icon.py`, regenerates the M15, M23 and M25
assets, builds an unsigned app, packs `Payload/Vice.app` into
`Vice_v1.15.0.ipa`, checks that the bundle contains `Info.plist` (bundle
`com.tyty97299.vice`, version `1.15.0`, build `27`), `default.metallib`, and
`Assets.car`, uploads the IPA as the `Vice_v1.15.0-ipa` artifact, and attaches
it to the release tagged `v1.15.0`. Before building, it compiles and runs
`Tools/M1SelfTest/main.swift` on macOS to check the M1 to M25 math and gameplay
checks plus the layout source-order check.

Install the unsigned IPA with Sideloadly or AltStore from a computer, signed
with your own Apple ID. It cannot go on the App Store, and a free Apple ID needs
a re-sign every 7 days. No paid entitlements or push notifications are used.

## Layout

```
Vice/App/             app delegate, Metal view controller, glass HUD
Vice/Core/            pure math and settings shared by renderer and self-test
Vice/Renderer/        Metal renderer, shaders, pass timestamps, math, procedural
                      mesh, capabilities, frame metrics
Vice/Assets.xcassets/ app icon, accent colour, launch background
Config/               Info.plist
Tools/                Python asset generators and the M1 math self-test
docs/PLAN.md          game design, architecture, asset strategy, milestones
.github/workflows/    macOS unsigned-IPA CI
Vice.xcodeproj/       Xcode project and shared scheme
```

## What is verified

- GitHub Actions on macOS compiles the app, packages the unsigned IPA, and runs
  the M1 math self-test (see the latest workflow run).
- The packaged IPA is inspected after download: the Mach-O is arm64, the bundle
  version is 1.15.0 build 27, and `default.metallib` contains the shader
  functions.
- The renderer has not been run on a physical iPhone yet. On-device visuals,
  the 60 fps target, EDR headroom, GPU timestamp support, and thermal behavior
  must be confirmed on an iPhone 15 Pro or newer.

## Documentation

Read [docs/PLAN.md](docs/PLAN.md) for the game vision, Marisol world design,
touch controls, renderer and engine architecture, streaming, physics, AI, asset
strategy, and milestone list.
