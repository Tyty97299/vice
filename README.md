# Vice

An original open-world crime action game for iPhone, set in the fictional
sun-soaked coastal city of Marisol in 1987. Swift + Metal 3. Everything runs on
the phone: no server, no account, no network at runtime.

Vice is its own game. It is not a port, clone, or fan project of any existing
title. The city, characters, story, brands, radio, map, art, and audio are
original to this project.

## Status: v1.5.0 (build 17) — M15 HUD, Art Polish and Slower Wanted

Vice 1.5.0 is the current release. It builds on v1.4.0 (M14 look pass),
v1.3.1 (launch crash hotfix, LayoutSafety) and v1.3.0 (M13 combat, firearms
and consequences), and keeps every earlier feature.

### M15 update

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
draws the app icon with `Tools/make_icon.py` and regenerates the M15 atlas and
icon PNGs with `Tools/generate_m15_assets.py`, builds an unsigned app, packs
`Payload/Vice.app` into `Vice_v1.5.0.ipa`, checks that the bundle contains
`Info.plist` (bundle `com.tyty97299.vice`, version `1.5.0`, build `17`),
`default.metallib`, and `Assets.car`, uploads the IPA as the
`Vice_v1.5.0-ipa` artifact, and attaches it to the release tagged `v1.5.0`.
Before building, it compiles and runs `Tools/M1SelfTest/main.swift` on macOS to
check the M1 to M15 math and gameplay checks plus the layout source-order
check.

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
  version is 0.1.1, and `default.metallib` contains the M1 shader functions.
- The renderer has not been run on a physical iPhone yet. On-device visuals,
  the 60 fps target, EDR headroom, GPU timestamp support, and thermal behavior
  must be confirmed on an iPhone 15 Pro or newer.

## Documentation

Read [docs/PLAN.md](docs/PLAN.md) for the game vision, Marisol world design,
touch controls, renderer and engine architecture, streaming, physics, AI, asset
strategy, and milestone list.
