# Vice Engine Map (v1.27.0 / M37)

This map is the reference for the Phase 1 engine work. It lists every source
file, the render pass order, the shader functions, the uniform layouts, the
material flags, the HUD views and the gameplay hooks that the self-test locks.
Keep it in step with the code when a file, pass, shader or flag changes.

## 1. Source layout

93 Swift files: 13 App, 58 Core, 22 Renderer. One Metal shader file
(`Vice/Renderer/Shaders.metal`, 32 functions). One self-test
(`Tools/M1SelfTest/main.swift`).

### App (13)

| File | Role |
| --- | --- |
| `Vice/App/AppDelegate.swift` | App entry, window and root controller. |
| `Vice/App/GameAudioEngine.swift` | Audio playback, cues and music mix. |
| `Vice/App/GameViewController.swift` | MTKView delegate, touch controls, HUD, minimap, status text, frame log. |
| `Vice/App/GraphicsSettingsOverlay.swift` | In-game graphics panel. |
| `Vice/App/LayoutSafety.swift` | `viceActivateConstraints` and hierarchy checks. |
| `Vice/App/M12Views.swift` | Interior fade, down overlay, event picker, status HUD. |
| `Vice/App/M13Views.swift` | Crosshair and weapon HUD. |
| `Vice/App/M14PlayerView.swift` | First-person viewmodel (gloves, sleeves, pistol, shotgun). |
| `Vice/App/M7HUDViews.swift` | Shared HUD style, glass card, cash, mission, performance, loading, first-run card. |
| `Vice/App/PhoneAudioTabView.swift` | Phone audio tab. |
| `Vice/App/PhoneMenuView.swift` | Phone shell, map, missions, money, outfits, weapons, graphics and settings tabs. |
| `Vice/App/ShopOverlayView.swift` | Shop overlay. |

### Core (54)

| File | Role |
| --- | --- |
| `Vice/Core/AudioCore.swift` | Audio settings, cue rules and mix math. |
| `Vice/Core/CarWorld.swift` | Traffic, parked cars, enter/leave, damage, obstacles. |
| `Vice/Core/CascadeMath.swift` | Shadow cascade fitting and texel snapping. |
| `Vice/Core/CashPickupWorld.swift` | Cash pickup drops and collection. |
| `Vice/Core/CharacterRig.swift` | Character skeleton and animation poses. |
| `Vice/Core/ChaseCamera.swift` | Chase camera pose and smoothing. |
| `Vice/Core/CityPlan.swift` | City grid, chunks, collision boxes, ground height. |
| `Vice/Core/CityStreamer.swift` | Chunk streaming and budgets. |
| `Vice/Core/DayNightCycle.swift` | Time of day, sun elevation and night factor. |
| `Vice/Core/EconomyWorld.swift` | Cash, bank, shops, outfits, property, saves. |
| `Vice/Core/ExposureMath.swift` | Auto exposure math. |
| `Vice/Core/M10Core.swift` | Adaptive quality, loading screen, performance overlay model. |
| `Vice/Core/M11Core.swift` | Car damage, tyres, repair, traffic life. |
| `Vice/Core/M12Core.swift` | Interiors, property upkeep, street events, health and down state. |
| `Vice/Core/M13Core.swift` | Weapons, ammo, melee, hit reactions, combat effects, version forwarders. |
| `Vice/Core/M14Core.swift` | Viewmodel animation, shoulder camera, contact shadows. |
| `Vice/Core/M15Core.swift` | HUD policy, HUD layout, wanted heat, atlas catalog. |
| `Vice/Core/M16Core.swift` | Performance budgets, traffic life, ambient set pieces. |
| `Vice/Core/M17Core.swift` | Sky look, wet street look, reset rules. |
| `Vice/Core/M18Core.swift` | Final review rules, release rules, performance review rules. |
| `Vice/Core/M19Core.swift` | v1.9.0 version, release rules, gameplay hook locks, reflection/debug/HUD rules. |
| `Vice/Core/M20Core.swift` | M20Version, crowd states, motion traits, notice blends, personal-space steering, prop footprints, M20BodyProfile and cloth tints. |
| `Vice/Core/M21Core.swift` | M21Version, lighting and tone-map rules, Marisol asset catalog and budgets, vehicle and street material rules. |
| `Vice/Core/M22Core.swift` | M22Version, M22UpdateRules, M22Frustum, M22CullRules, M22LodRules, M22Pool, M22AssetCatalog, M22CityLifeRules, M22PropCatalog and M22ShoreRules. |
| `Vice/Core/M23Core.swift` | M23Version, M23ReleaseRules, M23MaterialRules, M23AssetCatalog, M23LightingRules, M23SnapshotCatalog, M23ChangelogRules. |
| `Vice/Core/M24Core.swift` | M24Version, M24ReleaseRules, M24FogRules, M24CloudRules, M24MaterialRules, M24LightingRules, M24SnapshotCatalog (154 shots), M24ChangelogRules. |
| `Vice/Core/M25Core.swift` | M25Version, M25ReleaseRules, M25MaterialRules, M25LightingRules, M25CloudRules, M25SnapshotCatalog (161 shots), M25ChangelogRules. |
| `Vice/Core/M26Core.swift` | M26Version, M26ReleaseRules, M26MaterialRules, M26LightingRules, M26SnapshotCatalog (167 shots), M26ChangelogRules. |
| `Vice/Core/M27Core.swift` | M27Version (1.17.0 build 29), M27ReleaseRules, M27MaterialRules, M27LightingRules, M27IdleRules, M27SnapshotCatalog (172 shots), M27ChangelogRules. |
| `Vice/Core/M28Core.swift` | M28Version (1.18.0 build 30), M28ReleaseRules, M28MaterialRules, M28ShoreRules, M28LightingRules, M28LampRules, M28LampUniforms, M28IdleRules, M28IdleProfile, M28SnapshotCatalog (174 shots), M28ChangelogRules. |
| `Vice/Core/M29Core.swift` | M29Version (1.19.0 build 31), M29ReleaseRules, M29WantedRules, M29DamageZones, M29HUDLayout, M29PauseRules, M29SnapshotCatalog (204 shots), M29ChangelogRules. |
| `Vice/Core/M29HUDDraw.swift` | Shared CoreGraphics HUD, pause, settings and main menu renderer for snapshots and tests. |
| `Vice/Core/M30Core.swift` | M30Version (1.20.0 build 32), M30ReleaseRules, M30Screens, M30HUDLayout, M30DamageCardLayout, M30DamageRules, M30PauseRules, M30SnapshotCatalog (220 shots), M30ChangelogRules. |
| `Vice/Core/M31Core.swift` | M31Version (1.21.0 build 33), M31ReleaseRules, M31VehicleCraft wheel fit rules, M31SnapshotCatalog (227 shots), M31ChangelogRules. |
| `Vice/Core/M32Core.swift` | M32Version (1.22.0 build 34), M32ReleaseRules, M32BodyCraft body/wheel/dent rules, M32SnapshotCatalog (230 shots), M32ChangelogRules. |
| `Vice/Core/M33Core.swift` | M33Version (1.23.0 build 35), M33ReleaseRules, M33Screens, M33HUDLayout, M33SmokeRules, M33CrowdRules, M33SnapshotCatalog (254 shots), M33ChangelogRules. |
| `Vice/Core/M33HUDDraw.swift` | Shared CoreGraphics M33 HUD, HUD matrix/worst-case sheets, settings ON/OFF switches renderer. |
| `Vice/Core/M30HUDDraw.swift` | Shared CoreGraphics M30 HUD, damage card, settings/pause panels and UI snapshot renderer. |
| `Vice/Core/M9Core.swift` | Weather, archetypes, detail texture, quality tiers, prototype budget. |
| `Vice/Core/M9Skinning.swift` | Skinned character meshes and palettes. |
| `Vice/Core/MinimapMath.swift` | Minimap projection and heading arrow. |
| `Vice/Core/MissionWorld.swift` | Mission definitions, stages, timers and rivals. |
| `Vice/Core/NightDriveCamera.swift` | Night Drive camera path. |
| `Vice/Core/PedestrianWorld.swift` | Pedestrian simulation and crowd. |
| `Vice/Core/PlayerController.swift` | On-foot movement, sprint, stamina, collision. |
| `Vice/Core/PoliceWorld.swift` | Wanted stars, police units, officers, spikes, helicopter. |
| `Vice/Core/ProceduralText.swift` | Procedural neon and sign text. |
| `Vice/Core/ReflectionMath.swift` | Reflection backend choice, Fresnel, denoise weight, resolution. |
| `Vice/Core/RenderSettings.swift` | Quality tiers, debug views, settings store. |
| `Vice/Core/RenderTypes.swift` | Uniform structs shared with Metal. |
| `Vice/Core/SkyPresets.swift` | Sky presets and sky colours. |
| `Vice/Core/ThirdPersonCamera.swift` | Third-person camera pose. |
| `Vice/Core/VehiclePhysics.swift` | Car catalog and vehicle physics. |
| `Vice/Core/WetStreetMath.swift` | Puddle mask and rain ripple math. |

### Renderer (20)

| File | Role |
| --- | --- |
| `Vice/Renderer/CityMeshes.swift` | City mesh builder, collision world, reflection proxy. |
| `Vice/Renderer/CityMeshesM11.swift` | M11 car and traffic meshes. |
| `Vice/Renderer/CityMeshesM12.swift` | M12 interior and property meshes. |
| `Vice/Renderer/CityMeshesM14.swift` | M14 viewmodel and contact shadow meshes. |
| `Vice/Renderer/CityMeshesM15.swift` | M15 atlas signs, billboards, road markings. |
| `Vice/Renderer/CityMeshesM22.swift` | M22 LOD variants and city life props: palms, lamps, bollards, sea wall, lifeguard tower, dunes, rocks, buoys, shower, foam and car LOD. |
| `Vice/Renderer/CityMeshesM5.swift` | M5 surface materials and props. |
| `Vice/Renderer/CityMeshesM34.swift` | M34 attached bumper, broken lamp shards, glass crack overlays. |
| `Vice/Renderer/CityMeshesM35.swift` | M35 closed roof shell, greenhouse, clear headlight cluster, broken lamp and one-piece damaged bumper. |
| `Vice/Renderer/CityMeshesM32.swift` | M32 car body shape helpers: smooth body loft, curved greenhouse, character line and door seams, wrap-around tail lamps, shaped front/rear bumpers. |
| `Vice/Renderer/CityMeshesM6.swift` | M6 traffic and city detail. |
| `Vice/Renderer/CityMeshesM7.swift` | M7 shops, doors and mission props. |
| `Vice/Renderer/CityMeshesM9.swift` | M9 glass, neon, decals, metal and characters. |
| `Vice/Renderer/DeviceCapabilities.swift` | GPU family and ray tracing capability summary. |
| `Vice/Renderer/FrameMetrics.swift` | Frame timing samples and FPS. |
| `Vice/Renderer/Math.swift` | Matrix, vector and colour helpers. |
| `Vice/Renderer/PassTimestampRecorder.swift` | GPU pass timestamp sampling. |
| `Vice/Renderer/ProceduralMesh.swift` | City prototypes and reflection proxy. |
| `Vice/Renderer/M21TextureLibrary.swift` | MTKTextureLoader wrapper for Marisol PNG/ASTC textures with sRGB, mipmaps and private storage. |
| `Vice/Renderer/M23TextureLibrary.swift` | M23 PBR texture set loader: world albedo/normal/ORM, road/sidewalk/car/atlas ORM, prop normal/ORM, character atlas. |
| `Vice/Renderer/M23Environment.swift` | Runtime sky cubemap capture and mip chain for split-sum IBL and reflection fallback. |
| `Vice/Renderer/Renderer.swift` | Metal renderer: pipelines, targets, passes, simulation, HUD snapshot. |

### Other

- `Vice/Renderer/Shaders.metal` — all vertex, fragment and compute shaders.
- `Tools/M1SelfTest/main.swift` — pure-math self-test, runs on macOS CI.
- `Config/Vice-Info.plist` — bundle id, version keys from the project.
- `Vice.xcodeproj/project.pbxproj` — app target, source list, version settings.
- `.github/workflows/build-ipa.yml` — CI self-test, unsigned IPA build and release.
- `Vice/M21Assets/` — original Marisol source PNGs, manifest and cooked ASTC PVR files.
- `Vice/M22Assets/` — original M22 city life prop atlases (High 1024, Low 512), manifest, provenance ledger and cooked ASTC files.
- `Vice/M23Assets/` — original M23 PBR source maps (generated by `Tools/generate_m23_assets.py`), manifest, provenance ledger and cooked ASTC files.
- `Vice/M26Assets/` — original M26 face atlas (High 1024x512, Low 512x256), manifest and provenance (generated by `Tools/generate_m26_assets.py`).
- `Vice/M27Assets/` — M27 natural face atlas (High 2048x1024, Low 1024x512) and 2x2 cloth atlas (High 1024x1024, Low 512x512), manifest and provenance (generated by `Tools/generate_m27_assets.py`).
- `Vice/M28Assets/` — M28 sculpted face atlas (High 2048x1024, Low 1024x512) and layered cloth/hair atlas (High 1024x1024, Low 512x512), manifest and provenance (generated by `Tools/generate_m28_assets.py`).
- `Vice/M29Assets/` — 39 original @3x HUD icons, buttons and panels, manifest and provenance (generated by `Tools/generate_m29_assets.py`).
- `Tools/generate_m21_assets.py` — composes the Marisol source art and PBR maps.
- `Tools/cook_m21_assets.py` — cooks ASTC KTX/PVR textures in CI with PNG fallback.
- `Tools/generate_m23_assets.py` — builds the 21 M23 PBR maps with ORM packing AO=R, roughness=G, metallic=B.
- `Tools/cook_m23_assets.py` — cooks M23 ASTC KTX/PVR textures in CI with PNG fallback.
- `Tools/M23Snapshots/main.swift` — offscreen Metal harness for the 204-shot M29 snapshot catalog (real shadows, reflections, SSAO, bloom, auto exposure, rain, hero cars, skinned pedestrians, props and composited HUD states).
- `Tools/check_changelog.py` — CI gate for `CHANGELOG.md`.
- `CHANGELOG.md` — version history and per-CI-run build log.
- `docs/ASSET_PROVENANCE.md` — asset ledger, prompts, hashes and originality rules.
- `docs/ARCHITECTURE_MAP.md` — this map.

## 2. Frame graph (encoder order)

| # | Pass | Encoder | Output | Timed |
| --- | --- | --- | --- | --- |
| 0 | M23 environment capture | Render (6 faces + mip blit) | `m23Environment.cubemap` (RGBA16F, mipmapped) | — |
| 1 | Shadow cascades | Render (depth only) | `shadowTextures` (2 or 3 depth maps) | `shadow` |
| 2 | Scene HDR | Render | `sceneTexture` (direct RGBA16F) + `sceneMaskTexture` (R8 mask) + `indirectTexture` (indirect RGBA16F) + `depthTexture` (Depth32F) | `scene` |
| 3 | Reflection trace | Compute | `reflectionRawTexture` (quarter or half res) | `reflections` |
| 4 | Reflection denoise | Compute | `reflectionBlurTexture` (quarter or half res) | `reflections` |
| 5 | SSAO | Compute | `ssaoRawTexture` (half res) | `ssao` |
| 6 | SSAO blur | Compute | `ssaoBlurTexture` (half res) | `ssaoBlur` |
| 7 | Bloom downsample / upsample | Compute | `bloomDownTextures`, `bloomUpTextures`, `bloomResultTexture` | `bloom` |
| 8 | Auto exposure | Compute | `exposureTextures` ping-pong | `exposure` |
| 9 | Tone map / composite | Render | Drawable (SDR sRGB or EDR RGBA16F) | `toneMap` |

Scene pass draw order: sky full-screen triangle, instanced city prototypes,
skinned characters, tyre spray (additive), rain streaks (additive).

Reflection backend choice (`ReflectionMath.resolveBackend`):

| Quality | Preferred | Fallback when RT is not ready | Resolution | Denoise |
| --- | --- | --- | --- | --- |
| Low | cubemap | cubemap | quarter | 2x2 box |
| Medium | screen-space | screen-space | half | 3x3 bilateral |
| High | ray-traced | screen-space | quarter (RT) / half (SSR) | 3x3 bilateral |
| Ultra | ray-traced | screen-space | quarter (RT) / half (SSR) | 3x3 bilateral |

## 3. Shader functions (25)

### Vertex (10)

| Function | Pipeline |
| --- | --- |
| `skyVertex` | Sky |
| `envCaptureVertex` | M23 environment capture |
| `meshVertex` | Mesh (legacy single-model path) |
| `shadowVertex` | Shadow depth (legacy single-model path) |
| `cityVertex` | City instanced PBR, tyre spray |
| `cityShadowVertex` | City shadow depth |
| `skinnedVertex` | Skinned character PBR |
| `skinnedShadowVertex` | Skinned character shadow depth |
| `rainVertex` | Rain |
| `toneMapVertex` | Tone map |

### Fragment (6)

| Function | Pipeline |
| --- | --- |
| `skyFragment` | Sky |
| `envCaptureFragment` | M23 environment capture |
| `meshFragment` | City instanced PBR, skinned character PBR |
| `rainFragment` | Rain |
| `sprayFragment` | Tyre spray |
| `toneMapFragment` | Tone map / composite |

### Compute (9)

| Function | Pipeline |
| --- | --- |
| `ssaoKernel` | SSAO |
| `ssaoBlurKernel` | SSAO blur |
| `reflectionRTKernel` | Reflection RT |
| `reflectionSSRKernel` | Reflection SSR |
| `reflectionCubemapKernel` | Reflection cubemap |
| `reflectionDenoiseKernel` | Reflection denoise |
| `bloomDownsample` | Bloom downsample |
| `bloomUpsample` | Bloom upsample |
| `autoExposureKernel` | Auto exposure |

## 4. Uniform layouts

| Struct | Stride | Notes |
| --- | --- | --- |
| `FrameUniforms` | 1056 | Scene, shadow, reflection and tone-map passes. |
| `SSAOUniforms` | 240 | Half-res SSAO. |
| `SSAOBlurUniforms` | 48 | Bilateral SSAO blur. |
| `BloomUniforms` | 32 | Bloom downsample and upsample. |
| `ExposureUniforms` | 32 | Auto exposure. |
| `ReflectionUniforms` | 384 | Reflection trace and denoise. |
| `M23Uniforms` | 64 | Environment intensity/mips, atlas layout, PBR normal strengths, contact shadows and SSAO indirect strength. |

`FrameUniforms.postParams.w` carries the reflection strength (0.55 on Low
through `M19ReflectionRules.reflectionStrength`; the legacy
`GraphicsQuality.postStrength.w` stays 0 on Low). `fogParams.y` carries the
M14 High-tier reflection boost. `ReflectionUniforms.params2.w` is the M19 Low
box-denoise flag (1 on Low, 0 elsewhere).

## 5. Material flags (`MeshVertex.params.w`)

| Flag | Surface | Shader handling |
| --- | --- | --- |
| 0 | Generic / car paint / tyres | M23 world atlas trim on generic surfaces; metallic paint uses M21 clearcoat/flake plus M23 car paint ORM; tyres keep tread. |
| 1 | Wet street | M21 worn asphalt albedo/normal plus M23 road ORM (AO/roughness/metallic), puddles, ripples, darkening, reflection wetness. |
| 2 | Ocean water | Full wetness, stronger ripples, shore colour blend. |
| 3 | Lamp / beam emissive | Always-on emissive gate. |
| 4 | Reserved | No special branch. |
| 5 | Weathered stucco | M23 world atlas stucco cell (albedo/normal/ORM) over M5 noise, grain and stains. |
| 6 | Concrete | M23 world atlas rough concrete cell over M5 mottle and seams. |
| 7 | Stone | M23 world atlas stone cell over M5 speckle and courses. |
| 8 | Glass | Tinted, grimy, reflective wetness mask. |
| 9 | Foliage | M23 world atlas palm frond cell; vertex sway in `cityVertex`. |
| 10 | Sidewalk tiles | M21 worn concrete albedo/normal plus M23 sidewalk ORM, tile joints and tone. |
| 11 | Sand | M23 world atlas sand cell over M5 ripples and grain. |
| 12 | Promenade paving | M21 concrete PBR plus M23 sidewalk ORM at a wider scale, tile joints and tone. |
| 13 | Character skin | M23 character atlas skin cell (albedo/normal/ORM) plus pores, wrap light, warm rim. |
| 14 | Character cloth | M23 character atlas cloth cell plus weave and seams. |
| 15 | Character hair | M23 character atlas hair cell plus strand striations and sheen. |
| 16 | Character shoe | M23 character atlas leather cell plus polished leather. |
| 17 | Neon tube | Night and rain emissive boost. |
| 18 | Decals | M21 road wear mask plus M23 road ORM, wet sheen and contact shadow. |
| 19 | Metal | M23 world atlas painted metal cell, metallic boost and wet sheen. |
| 20 | Atlas PNG surface | M21 Marisol atlas sample, normal/roughness/emissive maps plus M23 atlas ORM, wear, grime, night glow. |
| 21 | M21 PBR reserved | M21 road, sidewalk, car paint and character material variants share flags 0 to 20. |
| 22 | M22 city life props | M22 prop atlas albedo on fragment texture slot 12 plus M23 prop normal/ORM, wear and night glow. |
| 23 | Courtyard lawn | M24 dedicated lawn material, never the world atlas. |
| 25 | Soft light pool | M25 radial ground light pool, one quad, discarded in daylight. |
| 28 | Clean sign atlas | M25 4x4 sign atlas with clamped UVs, mipmaps and 8x anisotropic filtering. |

## 6. M19 reflection mask, Low fallback and pipeline warming

`meshFragment` writes a second colour attachment (`SceneOut.mask`, `.r8Unorm`)
with the reflection mask byte:

| Bit | Value | Surface |
| --- | --- | --- |
| 1 | 1 | Wet road / puddle (flag 1, wetness > 0.01) |
| 2 | 2 | Ocean (flag 2, wetness > 0.01) |
| 4 | 4 | Car clearcoat (`clearcoat > 0.01`) |
| 8 | 8 | Glass (flag 8) |
| 16 | 16 | Key storefront (flag 8 and world Y < 4.6 m) |

Sky, rain and spray write mask 0; rain and spray blend attachment 1 with
zero/one so the mesh mask stays intact. The reflection kernels trace only
masked pixels (one ray per masked pixel on RT), and the tone map weights
reflections only on masked pixels: wet road and ocean use wetness, car
clearcoat, glass and key storefronts keep at least 0.65, unmasked surfaces get
none.

- Low runs `reflectionCubemapKernel` at quarter resolution with the M23
  runtime sky cubemap, a 2x2 box denoise branch and frame reflection strength
  0.55.
- High and Ultra run `reflectionRTKernel` at quarter resolution when ray
  tracing is ready; misses use the M23 sky cubemap. Atomic counters in four
  rotating 16-byte shared buffers record `rt_rays`, `rt_masked_pixels` and
  `rt_threads`; the renderer logs them at most once per second.
- Medium and the SSR fallback stay at half resolution.
- Both SDR and EDR tone-map pipelines are compiled at init;
  `setOutputPixelFormat` only swaps them.
- Shadow maps and atlases are cached for all four tiers at init. Target sets
  (scene, mask, depth, AO, reflection, bloom) are cached per quality and
  drawable size on the first frame. Memory pressure keeps only the active
  tier.
- The first frame dispatches one tiny threadgroup through the SSR, cubemap,
  RT and denoise kernels (`warmUpReflectionPipelines`). `pipelinesWarmed`
  gates the loading overlay dismissal.

## 7. HUD and UI views (29 `UIView` classes)

- `GameViewController` — root controller and HUD owner.
- `GameHUDView` — legacy title and stats panels (hidden by default; opt-in debug panel in M19).
- `MoveStickView` — virtual move stick.
- `WantedHUDView` — six-star wanted HUD.
- `MinimapView` — minimap, markers and north marker.
- `GraphicsSettingsOverlay` — in-game graphics panel.
- `M7GlassCardView` — frosted glass card with sheen and rim.
- `CashHUDView` — cash and bank pill with popup.
- `MissionHUDView` — mission line and result banner.
- `PerformanceOverlayView` — compact performance numbers.
- `LoadingOverlayView` — loading screen.
- `FirstRunCardView` — first-run controls card.
- `M12StatusHUDView`, `M12DownOverlayView`, `M12EventPickerView`, `InteriorFadeView` — M12 HUD.
- `M13CrosshairView`, `M13WeaponHUDView` — M13 combat HUD.
- `M14PlayerView` — first-person viewmodel.
- `PhoneMenuView`, `PhoneMapView`, `PhoneMissionsTabView`, `PhoneMoneyTabView`, `PhoneOutfitsTabView`, `PhoneWeaponsTabView`, `PhoneGraphicsTabView`, `PhoneSettingsTabView`, `PhoneAudioTabView` — phone shell and tabs.
- `ShopOverlayView` — shop overlay.

## 8. M19 debug toggle and HUD tokens

`RenderSettings.showDebugInfo` (key `vice.graphics.debugInfo`, default false,
settings version stays `"5"`) controls every raw renderer string:

- `M19DebugRules` builds the plain status line and quality summaries, and the
  debug line with `REFL`, `SDR`/`EDR`, timing, `HW RT`, chunk and memory text.
- `GameViewController.currentStatusText()` returns the plain line;
  `currentDebugStatusText()` returns the debug line. The graphics overlay
  shows the debug line only when the switch is on.
- `GameHUDView.setDebugEnabled(_:)` reuses the hidden legacy stats panel as
  the opt-in debug panel. The legacy title panel stays hidden.
- `PerformanceOverlayView` is visible only when both `showDebugInfo` and
  `showPerformanceOverlay` are on.
- `GraphicsSettingsOverlay` and `PhoneGraphicsTabView` both have a
  `DEBUG INFO` switch and show plain quality summaries by default.

`M19HUDTokens` holds the 4/8 pt grid spacing, border, fill and text alpha
values used by touch controls, `M7Style`, `M7GlassCardView`, the graphics
overlay, the phone graphics tab and `MinimapView` (border 1.8 pt, arrow scale
1.2, north marker radius 10 pt).

## 9. Gameplay hooks locked by M19

`M19GameplayHooks` in `Vice/Core/M19Core.swift` drives the real Core rules:

| Hook | Core API |
| --- | --- |
| Driving | `VehiclePhysics.initialState` / `update`, `CarCatalog` |
| Enter / exit | `CarWorld.nearestCar` / `enterCar` / `setDrivenState` / `leaveCar` |
| On foot | `PlayerController.startState` / `update`, stamina |
| Combat | `WeaponLoadout.grant`, `WeaponRules.fire`, `MeleeState.start` |
| Minimap | `MinimapMath.normalized` / `arrowDirection` / `point` |
| Wanted | `PoliceWorld.reportCrime`, `desiredComposition` |

The M19 self-test section in `Tools/M1SelfTest/main.swift` checks these hooks
and checks that this map lists every Swift file, shader function and material
flag.

## 10. M21 lighting, Marisol assets and materials

- **Lighting**: `M21LightingRules` drives golden-hour warmth, cool sky fill,
  warm ground bounce, shadow contrast, night glow and the filmic tone map.
  `meshFragment` adds the fill/bounce term and samples the M21 PBR maps;
  `toneMapFragment` uses `m21ToneMap` for deep blacks and protected colour.
- **Assets**: `Vice/M21Assets/manifest.json` lists 45 original source PNGs.
  `M21TextureLibrary` loads them with `MTKTextureLoader` using `.SRGB` for
  colour/emissive maps, linear for normal/roughness, generated mipmaps and
  private storage. Cooked ASTC KTX/PVR files in `Vice/M21Assets/cooked` win;
  the source PNG is the fallback. `M21UIAssets` in `M7HUDViews.swift` loads
  the HUD and phone icons, phone wallpaper and minimap art directly from the
  bundled `M21Assets/source` folder.
- **Budgets**: world textures fit 24 MB on Low, 40 MB on Medium, 64 MB on High
  and 80 MB on Ultra. The IPA target is 80 MB and the hard cap is 150 MB.
- **Vehicles and streets**: `M21VehicleRules` and `M21StreetRules` cover
  clearcoat, wheel spin and steer, brake and headlight glow, road wear, curbs,
  sidewalks, crosswalks and lane markings. M19 reflection mask bits and High
  ray-traced reflections are unchanged.

## 11. M23 full PBR, ACES, environment and snapshots

- **Materials**: `M23MaterialRules` maps flags to the 4x4 world atlas cells
  (stucco, painted/rough concrete, stone, terrazzo, wood, painted/corrugated
  metal, roof tile, asphalt patch, sand, palm bark/frond, fabric, leather,
  trim), the 2x2 character atlas (skin, cloth, hair, leather), and dedicated
  road, sidewalk, car paint, prop and atlas ORM maps. ORM packing is AO=R,
  roughness=G, metallic=B. `M23AssetCatalog` lists 21 ASTC 4x4 maps and keeps
  total world texture bytes inside the Low/Medium/High/Ultra budgets.
- **Lighting**: `M23LightingRules` drives golden-hour weight, key warmth,
  fill/bounce, bloom intensity and threshold, height fog density/colour, SSAO
  radius/intensity/samples, contact shadow strength and the ACES Filmic tone
  map with a controlled grade. `M23LightingRules.toneMap` mirrors
  `m23ToneMap` in `Shaders.metal`.
- **Environment**: `M23EnvironmentCapture` renders the current sky into a
  mipmapped RGBA16F cubemap before the scene pass. `meshFragment` samples it
  for diffuse irradiance and prefiltered specular IBL with the split-sum
  BRDF; glass, clearcoat and the reflection kernels use the same cubemap.
- **Indirect-only SSAO**: the scene pass writes direct light to attachment 0,
  the reflection mask to attachment 1 and indirect light to attachment 2.
  `toneMapFragment` combines `direct + indirect * mix(1, ao, strength)` so
  SSAO never darkens direct key light or sky pixels.
- **Snapshots**: `M23SnapshotCatalog` defines 108 shots across 12 districts and
  9 times of day (including golden hour, night and night rain) with focus
  categories for cars, crowds, storefronts, signs, props, collisions,
  shoreline and wet reflections. `Tools/M23Snapshots/main.swift` renders them
  offscreen with the real shaders and writes a contact sheet.
- **Changelog**: `M23ChangelogRules` and `Tools/check_changelog.py` require
  every version from 1.0.0 to 1.13.0 and a dated CI run entry under the
  current version.

## 12. M24 visual fidelity pass

- **Version and release**: `M24Version` defines 1.14.0 build 26, tag `v1.14.0`,
  `Vice_v1.14.0.ipa` and `Vice_v1.14.0_screenshots.zip`. `M13Version` forwards
  to it.
- **Ground mapping**: `M24MaterialRules` maps flag 1 to dark worn asphalt,
  flag 10 to concrete/tan terrazzo sidewalk, flag 12 to pale stone promenade
  pavers, flag 11 to warm beige sand, flag 23 to courtyard lawn and flag 2 to
  water. None of them sample the 16-cell world atlas, and emissive lamps, neon
  pools and lit windows are excluded from the world atlas in `meshFragment`.
- **Fog and clouds**: `M24FogRules` sets day density 0.00055, night +0.00045,
  golden hour +0.00035, rain +0.0012, tier scale 0.85/0.95/1.0 and clamp
  0.0004..0.004; fog starts at 28 m in `meshFragment`. `M24CloudRules` matches
  the domain-warped soft fbm clouds in `evaluateSky`.
- **Facades, palms and cars**: facades get grime, darker shaded sides and PBR
  stucco/concrete/stone; `addPalm` builds bark-panel trunks and green leaflet
  fronds and `addM22PalmTall` reuses it; car paints, glass and lenses are
  darker and richer in `CityMeshesM5.swift`.
- **Lighting**: `M24LightingRules` sets SSAO radius 0.85, bias 0.02, intensity
  1.55, 10/14/20 samples by tier, direct AO strength 0.55, contact shadow
  strength 0.85, radius 1.10, height 0.16 and bloom threshold 0.85. Night
  lamps, neon, headlights, taillights and lit shop windows get emissive boosts
  and bloom in `meshFragment` and `toneMapFragment`.
- **Snapshots**: `M24SnapshotCatalog` defines 154 shots: 108 grid, 9 material
  close-ups, 8 debug views (shadows, SSAO, bloom, reflections, environment
  reflections, fog, ACES, Low vs High split), 16 Low/High pair shots, 5
  collision shots and 8 close cameras. `Tools/M23Snapshots/main.swift` renders
  them through the real shadow, reflection, SSAO, bloom, exposure and rain
  passes.
- **Changelog**: `M24ChangelogRules` and `Tools/check_changelog.py` require
  every version from 1.0.0 to 1.14.0 and a dated CI run entry under 1.14.0.

## 13. M25 visual polish pass

- **Version and release**: `M25Version` defines 1.15.0 build 27, tag `v1.15.0`,
  `Vice_v1.15.0.ipa` and `Vice_v1.15.0_screenshots.zip`. `M13Version` forwards
  to it.
- **Material flags**: flag 25 is the soft radial light pool (one quad, radial
  falloff, discarded in daylight); flag 28 is the clean 4x4 sign atlas with
  clamped UVs, mipmaps and 8x anisotropic filtering; flag 13 carries face
  atlas UVs on the head. `M25MaterialRules` names the cells and constants.
- **Shared character builder**: `Vice/Core/M9Skinning.swift` is the one
  skinned character builder for the iPhone app and the snapshot harness. The
  vertex is 112 bytes with a face UV; the head samples the 4x2 face atlas;
  neck, shoulders, elbows, hands, hair, clothing folds and seams are part of
  the shared mesh. `Renderer.swift` draws pedestrians through
  `addSkinnedCharacter(style:pose:tint:)`.
- **Signs and atlases**: `Tools/generate_m25_assets.py` writes
  `Vice/M25Assets/source/M25SignAtlasHigh/Low.png` and
  `M25FaceAtlasHigh/Low.png` with manifest and provenance. The renderer loads
  them as textures 26 and 27; the harness binds the same slots.
- **Lighting and bloom**: `M25LightingRules` raises the bloom threshold to
  1.20, uses 3/4 bloom mips, lowers the composite multiplier, keeps lamp
  lenses small and lamp emissive at 3.0, and retires the flat contact-shadow
  quads.
- **Ground, facades, palms and cars**: warm varied sidewalks with subtle
  joints, fbm dune sand, stone pilasters and cornices with storefronts and
  awnings, feathered palm fronds with ringed trunks and base flare, and modern
  rounded cars with wheel arches, dark glass greenhouses, pillars and subtle
  chrome.
- **Clouds**: the probe sky shot showed the procedural cloud layer read as
  translucent cards, so the cloud layer is removed from `evaluateSky` and
  `M25CloudRules.enabled = false`; the dome keeps its gradient, sun/moon, stars
  and haze for a clean blue sky.
- **Snapshots**: `M25SnapshotCatalog` defines 161 shots: the 154 M24 shots
  with `m25_` ids plus 7 new close-ups (face at 1.5 m, car front 3/4 at 3 m,
  night sign, trash bin, hydrant, sidewalk check, sky).
- **Changelog**: `M25ChangelogRules` and `Tools/check_changelog.py` require
  every version from 1.0.0 to 1.15.0 and a dated CI run entry under 1.15.0.

## 14. M26 realism pass

- **Version and release**: `M26Version` defines 1.16.0 build 28, tag `v1.16.0`,
  `Vice_v1.16.0.ipa` and `Vice_v1.16.0_screenshots.zip`. `M13Version` forwards
  to it.
- **Face atlas**: `Tools/generate_m26_assets.py` writes
  `Vice/M26Assets/source/M26FaceAtlasHigh.png` (1024x512) and
  `M26FaceAtlasLow.png` (512x256) with manifest and provenance. The redrawn
  4x2 atlas adds white sclera, dark iris and pupil, upper lid line, brows,
  shaded nose bridge with nostrils, defined lips and warm cheek/jaw shading.
  The renderer and harness load it into the existing face texture slot 27;
  the M25 sign atlas stays in slot 26.
- **Shared character builder**: `M9Skinning.swift` adds brow ridge,
  cheekbones, nose bridge/tip/nostrils, lips, inner ears, layered hair with a
  hairline, sideburns and quiff, hands with a finger block and thumb, tapered
  forearms, shoes with toe cap, heel counter, tongue and laces, waist shaping
  and clothing collar, pocket and seam detail. `M9Core.swift` widens male
  shoulders, warms skin tones and raises the skinned budget to 6144 vertices
  and 24576 indices per style.
- **Sky and night lighting**: `evaluateSky` adds a soft warm sun halo, horizon
  haze and a warm night city glow, with stronger stars. `meshFragment` adds a
  stronger cool blue night ambient (`M26MaterialRules.nightAmbient`), warmer
  stronger streetlight pools (flag 25), and emissive caps for storefronts,
  shop signs, lit windows, sign atlas and lamps/headlights.
- **Ground and water**: sidewalks are warm grey, about 20-25% darker, with
  stains, repair patches and deeper expansion joints; night roads are darker
  and less blue; sand adds dune undulation, footprints, ripples and a dark
  wet shoreline band; water adds shallow turquoise near shore, an animated
  white foam edge, wave normal detail and golden-hour sun glitter.
- **Cars, palms and city**: cars get an upright squared front, body-colour
  grille surround with slats, hood creases, flush clear headlight lenses over
  dark housings with projectors, larger wheel wells with black arch lips,
  black rubber tyres with sidewall rings and machined five-spoke alloys.
  Palms get nine ringed trunk segments, eighteen arching fronds with dense
  leaflets, a fuller crown, five coconuts and a dead brown skirt; LODs match.
  Facades add varied stucco/concrete/stone walls, recessed window reveals,
  mullions, balconies with railings, grime streaks, parapet caps, roofline
  variation and a distant skyline backdrop; storefront signs and doorways are
  trimmed and dimmed; bins get ribs and bands; hydrants get matte cast iron,
  bolts and paint wear.
- **Snapshots**: `M26SnapshotCatalog` defines 167 shots: all 161 M25 shots
  with unchanged cameras, times and groups under `m26_` ids, plus 6 close-ups
  (character full body 2.5 m, car side 4 m, palm crown 3 m, night shopfront
  with interior, shoreline water edge, downtown facade 5 m).
- **Changelog**: `M26ChangelogRules` and `Tools/check_changelog.py` require
  every version from 1.0.0 to 1.16.0 and a dated CI run entry under 1.16.0.

## 15. M27 realism pass

- **Version and release**: `M27Version` defines 1.17.0 build 29, tag `v1.17.0`,
  `Vice_v1.17.0.ipa` and `Vice_v1.17.0_screenshots.zip`. `M13Version` forwards
  to it.
- **Assets**: `Vice/M27Assets` holds `M27FaceAtlasHigh.png` (2048x1024),
  `M27FaceAtlasLow.png` (1024x512), `M27ClothAtlasHigh.png` (1024x1024) and
  `M27ClothAtlasLow.png` (512x512), generated by
  `Tools/generate_m27_assets.py`. The renderer and harness bind the face atlas
  at slot 27 and the cloth atlas at slot 22 on both tiers.
- **Characters**: `M9Skinning.swift` rebuilds torso, shoulders, arms, hands
  with fingers and thumb, neutral face, layered hair and fitted clothing;
  `CharacterRig.swift` applies the M27 natural idle stance; `CityMeshesM5.swift`
  updates the M5 head and buttons. Harness pedestrians use
  `M27IdleRules.animation` and `M9SkinCatalog.skinPalette`.
- **Cars**: `CityMeshesM5.swift` rebuilds `addM5WheelArch` as a flush dark
  liner with no paint flare, `addM5SedanTop`, `addM5CoupeTop` and
  `addM5PickupTop` as upright three-box/SUV cabins with rubber trim, chrome
  beltline, flat glass and flat roofs, plus a boxier body loft.
- **Palms**: `ProceduralMesh.addPalm` uses bent ten-segment rachises, 14 arching
  and 6 upright fronds with 34 narrow curved leaflets per side, drooping tips,
  varied greens, six coconuts and a dead skirt; M22 palm LODs stay intact.
- **Night pools**: `CityProto.isLightPool` marks flag-25 prototypes. Renderer
  and harness skip them in the opaque loop and draw them after all opaque and
  skinned draws with an additive pipeline (`poolPipeline`) and no depth write.
  The shader pool branch outputs light only, `pow(1 - r, 2.8)` to zero.
- **Storefronts**: `addM7StoreShell` has `hollowFront` for Tide Mart, which
  builds a 3D interior with floor, walls, ceiling lights, back shelves, centre
  gondola, fridge, counter, promo bin, interior OPEN sign, window frames and
  an inward-swung glass door.
- **Facades and skyline**: `addM17WindowFrame` adds recessed reveals, double
  mullions and drip grime; towers add floor bands, rain streaks and curtains;
  `addM26DistantSkyline` builds 14 varied towers with crowns, spires, twin
  fins, roof beacons and four window grids; shader adds M27 distance haze.
- **Shoreline and ground**: water uses a wavy waterline, eased fbm foam and
  calmer normals; sand is smooth, fine-grained with a wet band; sidewalks and
  promenade are warm grey concrete.
- **Snapshots**: `M27SnapshotCatalog` defines 172 shots: the first 167 M26
  shots unchanged under `m27_` ids, 3 new close-ups
  (`m27Close_naturalCrowd3m`, `m27Close_tideMartInterior2m`,
  `m27Close_nightPoolCheck`) and a daytime downtown Low/High pair
  (`m27_pair_downtownDay_low`, `m27_pair_downtownDay_high`).
- **Changelog**: `M27ChangelogRules` and `Tools/check_changelog.py` require
  every version from 1.0.0 to 1.17.0 and a dated CI run entry under 1.17.0.

## 16. M28 quality pass

- **Version and release**: `M28Version` defines 1.18.0 build 30, tag `v1.18.0`,
  `Vice_v1.18.0.ipa` and `Vice_v1.18.0_screenshots.zip`. `M13Version` forwards
  to it. `M28MaterialRules`, `M28ShoreRules`, `M28LightingRules`, `M28LampRules`
  and `M28IdleRules` hold the shared M28 constants; `M28LampUniforms` matches
  the Metal lamp-fill struct and `M28LampRules.nearest` picks the eight nearest
  lamp pool instances for the app and the harness.
- **Assets**: `Vice/M28Assets` holds `M28FaceAtlasHigh.png` (2048x1024),
  `M28FaceAtlasLow.png` (1024x512), `M28ClothAtlasHigh.png` (1024x1024) and
  `M28ClothAtlasLow.png` (512x512) from `Tools/generate_m28_assets.py`. The
  renderer and harness bind the M28 face atlas at slot 27 and the cloth atlas
  at slot 22 on both tiers.
- **Characters**: `M9Skinning.swift` builds one continuous torso-to-arm sweep
  per side, a sculpted head with brow ridge, eye sockets, nose, jaw and
  ears, a rounded neck and folded collar, layered hair and thicker tapered
  fingers. `CharacterRig.swift` applies `M28IdleRules.profile` offsets for
  arm bend, wrist relax, foot placement, hip shift and head turn; pedestrians
  seed `m28IdleSeed` and harness pedestrians use `M28IdleRules.animation`.
- **Cars**: `CityMeshesM5.swift` cuts circular wheel wells with a deep dark
  inner well, painted rolled lip and tyres seated inside the bodywork, and
  smooths the sedan, coupe and SUV/pickup bodies with beltlines, pillars,
  bumpers, grille, lenses, mirrors, handles, caps, creases and clearcoat.
- **Shoreline and skyline**: `addCitySand` and `addCityWater` follow
  `M28ShoreRules.shoreZ`; the shader uses the same curve for the wet band and
  lacy foam, drops the sand atlas sampling, calms mid-water glint, strengthens
  distance haze and adds low filler and varied crowns to the 20-tower skyline
  with dimmer windows.
- **Night**: shader widens the PCF radius and floors shadow visibility at
  night, raises ambient, widens the additive pools to `pow(1 - r, 2.1)` with
  UV scale 0.78, and adds warm lamp fill from `M28LampUniforms` bound at
  fragment buffer 2 in both renderer and harness.
- **Tide Mart**: flag-29 glass panes draw in the additive overlay pass for the
  store prototypes (opaque pass discards them), with slim frames, a clear door
  handle and a shared round ribbed metal bin with a domed lid replacing both
  red boxes.
- **Sidewalk**: flag 10 and flag 12 use warm grey concrete with slab joints,
  stains, patches and aggregate.
- **Snapshots**: `M28SnapshotCatalog` defines 174 shots: the first 172 M27
  shots unchanged under `m28_` ids plus
  `m28_172_m28Close_characterHeadShoulders1_2m` and
  `m28_173_m28Close_shorelineFoamGround`.
- **Changelog**: `M28ChangelogRules` and `Tools/check_changelog.py` require
  every version from 1.0.0 to 1.18.0 and a dated CI run entry under 1.18.0.

## 17. M29 gameplay and HUD pass

- **Version and release**: `M29Version` defines 1.19.0 build 31, tag `v1.19.0`,
  `Vice_v1.19.0.ipa` and `Vice_v1.19.0_screenshots.zip`; `M13Version` forwards
  to it. `M29ReleaseRules` holds the release checks.
- **Wanted and police**: `M29WantedRules` gives direct star gains per crime;
  `PoliceWorld.reportCrimeM29`, `reportAssaultM29`, `reportKillingM29`,
  `reportRobberyM29` and `reportBountyCallM29` raise stars at once up to six.
  `Renderer` calls the M29 methods and `WantedHUDView` reads the live stars.
- **HUD**: `M29HUDLayout` holds the layout tokens and overlap checks.
  `M29HUDViews.swift` adds `M29UIAssets`, `M29ZoneDiagramView`,
  `M29VehicleHUDView`, `M29PauseMenuView` and `M29MainMenuView`.
  `M12StatusHUDView` is compact bottom-left; `WantedHUDView` and the weapon
  chip are top-left; the pause button is top-center; the vehicle card is
  bottom-right; the old PHONE/GRAPHICS buttons and center health panel are
  hidden.
- **Pause**: `M29PauseRules` defines Resume, Settings (graphics quality,
  audio, controls) and Main Menu; `GameViewController` pauses simulation and
  audio while any pause or main menu state is open.
- **Punch and damage**: `Renderer` buffers punch taps, hits nearby people and
  cars, and shows a hit marker and impact effect. `VehicleDamageState` adds
  left, right and roof zones; `M29DamageZones` maps the same state to the HUD
  diagram and the renderer draws matching dents, glass, lamps, bumpers and
  roof crush.
- **Cars**: `CityMeshesM5.swift` adds ten-spoke wheels, brake calipers, tread
  blocks, reflective glass, grille mesh, fog lamps, rear diffuser and a
  shark-fin antenna; `CarKind.suv` adds the Harbor SUV class.
- **Snapshots**: `M29SnapshotCatalog` defines 204 shots: the first 174 M28
  shots under `m29_` ids, 18 HUD/menu states and 12 car, damage, punch and
  police close-ups. `M29HUDDraw` composites the HUD in the harness.
- **Changelog**: `M29ChangelogRules` and `Tools/check_changelog.py` require
  1.19.0, build 31 and a dated CI run entry.

## 18. M30 UI and graphics pass

- **Version and release**: `M30Version` defines 1.20.0 build 32, tag `v1.20.0`,
  `Vice_v1.20.0.ipa` and `Vice_v1.20.0_screenshots.zip`; `M13Version` forwards
  to it. `M30ReleaseRules` holds the release checks.
- **Responsive screens**: `M30Screen`/`M30Screens` define iPhone 15 Pro+
  393x852 portrait and 852x393 landscape with safe areas, plus 375x667 and
  667x375 SE screens. `M30HUDLayout` holds edge, pill, minimap, pause, health
  and vehicle-card tokens; `M30PauseRules` drives the responsive pause and
  settings panels, and `GameViewController` applies the shared metrics.
- **Damage card**: `M30DamageCardLayout` and `M30DamageRules` define the
  196x110 pt `CAR DAMAGE` card, damage percent line, single-column zone rows
  and worst-zone highlight; `M29VehicleHUDView` and `M29ZoneDiagramView` draw
  it in the app and `M30HUDDraw` draws the same layout in UI snapshots.
- **HUD polish**: glass pause chip (blur plus two white bars), spaced cash,
  wanted and HORN pills, translucent MOVE joystick; health, wanted stars,
  punch, GET OUT and HANDBRAKE remain in place.
- **Graphics**: Harbor SUV uses mid-size proportions and a new
  `addM30SuvTop` cabin; glass shader uses a clean dark tint with flat normal;
  paint shader adds a stronger, tighter clearcoat; localized dent mesh and
  shallow damage placement remove blobs, hood bulge and raised roof slabs.
- **Snapshots**: `M30SnapshotCatalog` defines 220 shots: the 204 M29 shots
  unchanged under `m29_` ids, `m30_204_punchHitTarget` and 15 UI shots
  rendered by `M30HUDDraw.renderUIShot` at 2x logical point sizes.
- **Changelog**: `M30ChangelogRules` and `Tools/check_changelog.py` require
  every version from 1.0.0 to 1.20.0, build 32 and a dated CI run log.

## 19. M31 vehicle craft pass

- **Version and release**: `M31Version` defines 1.21.0 build 33, tag `v1.21.0`,
  `Vice_v1.21.0.ipa` and `Vice_v1.21.0_screenshots.zip`; `M13Version`
  forwards to it. `M31ReleaseRules` holds the release checks (227 shots,
  39 assets, 390 MB zip cap).
- **Wheel fit**: `M31VehicleCraft` shares tyre width, track, arch clearance
  and flare clearance between the app renderer and the snapshot harness so
  sedan, coupe, SUV, police, traffic and rival wheels sit in the arches with
  no clipping.
- **Wheel mesh**: `addM5Wheel` builds the rounded tyre with sidewall ribs,
  tread grooves, 28 tread blocks and shoulder lugs plus a deep 14-spoke alloy
  rim with lip, dish, hub, five lug nuts, brake disc and red caliper.
- **Body, bumpers and lights**: `CityMeshesM5.swift` removes the pale-blue
  glow and long side bar, adds satin arch flares, sill, shoulder line, door
  seams, handles, dark window trim, mirrors, wrap-shaped bumpers, grille
  inset, flush headlight lenses, flat inset rear clusters, trunk lip,
  diffuser fins and exhaust tips; `addM30SuvTop` reshapes the upright SUV
  tailgate and hatch glass, and `addM5CoupeTop` lengthens and lowers the
  coupe roof. `Shaders.metal` flattens paint normals, calms clearcoat and
  widens the glass reflection.
- **Damage**: `CityMeshesM11.swift` builds the faceted folded dent, formed
  hanging bumper and broken lamp with shards; `Renderer.swift` and
  `Tools/M23Snapshots/main.swift` place folded patches on hood, trunk, doors
  and roof with the right surface normal plus bumper and lamp swaps.
- **Snapshots**: `M31SnapshotCatalog` defines 227 shots: the 220 M30 shots
  (`m29_*` 204, `m30_204_punchHitTarget`, 15 UI shots) unchanged, plus
  `m31_220_wheelCloseUp`, `m31_221_damagedFrontThreeQuarter`,
  `m31_222_damagedRearThreeQuarter`, `m31_223_roofDent`, `m31_224_suvRear`,
  `m31_225_suvSide` and `m31_226_coupeSide`.
- **Changelog**: `M31ChangelogRules` and `Tools/check_changelog.py` require
  every version from 1.0.0 to 1.21.0, build 33, a dated CI run log and the
  `### Build log v1.21.0` section.

## 20. M32 car body shape pass

- **Version and release**: `M32Version` defines 1.22.0 build 34, tag `v1.22.0`,
  `Vice_v1.22.0.ipa` and `Vice_v1.22.0_screenshots.zip`; `M13Version`
  forwards to it. `M32ReleaseRules` holds the release checks (230 shots,
  39 assets, 390 MB zip cap).
- **Body shape**: `CityMeshesM32.swift` builds the smooth closed body loft
  with `M32BodyCraft.bodySideX` rounded rocker and shoulder, barrel, character
  crease at 60% height and fender haunches. Curved roofs crown with
  tumblehome, windshields and rear glass use curved grids, and A/C pillars, B
  pillars and seals sit flush with no hard vertical side seam.
- **Details**: surface-following door seams, recessed handles, raised
  character line and hood/trunk shut lines; wrap-around rear lamps with
  bezel, lens ribs, reverse lamp and quarter wrap; separate front and rear
  bumpers with corner wraps, recessed plate pocket, diffuser and exhaust tips.
  `CityMeshesM6.swift` police roof and door livery follow the curved body.
- **Wheels and damage**: `M32BodyCraft` tucks wheels 0.030 m inboard inside the
  rolled flare with full-lock and compression clearance on every car kind.
  `CityMeshesM11.swift` builds the smooth concave dent bowl with graded
  primer centre and raised creased rim, and the bent wrap-around damaged
  bumper cover with grille cavity, crossmember, brackets, plate and fasteners.
- **Snapshots**: `M32SnapshotCatalog` defines 230 shots: all 227 M31 shots
  (`m31_*` 7 close-ups, 15 UI shots and earlier shots) unchanged, plus
  `m32_227_damagedBumperCorner`, `m32_228_rearLampCloseUp` and
  `m32_229_bodySideShoulder`.
- **Changelog**: `M32ChangelogRules` and `Tools/check_changelog.py` require
  every version from 1.0.0 to 1.22.0, build 34, a dated CI run log and the
  `### Build log v1.22.0` section.


## 21. M33 HUD, smoke, crowd and car polish

- **Version and release**: `M33Version` defines 1.23.0 build 35, tag `v1.23.0`,
  `Vice_v1.23.0.ipa` and `Vice_v1.23.0_screenshots.zip`; `M13Version` forwards
  to it. `M33ReleaseRules` holds the release checks (254 shots, 39 assets,
  420 MB zip cap).
- **HUD**: `M33HUDLayout` solves one top row and one bottom cluster from the
  real screen, safe area, handedness, mode, wanted count and HUD scale, with
  overlap, safe-area and text-fit checks across 6.7" landscape, 6.1",
  SE portrait and SE landscape. `M33HUDDraw.swift` renders the full HUD,
  four HUD matrix sheets, four worst-case shots and ON/OFF switches.
  `GameViewController` detaches the old HUD constraints and applies the
  solver frames; `M29HUDViews` uses `M33SwitchControl` for clear ON/OFF text.
- **Smoke**: `M33SmokeRules` specifies light, multi-puff tire, crash, engine,
  chimney and exhaust smoke; `CityMeshesM11.addM11Smoke` is a seven-lobe soft
  cluster, and `Renderer` emits crash bursts, engine and rooftop chimney smoke
  with the pooled emitter under the existing caps.
- **Crowds**: `M33CrowdRules` builds singles and spaced pairs with loose
  three-person bus queues; `PedestrianWorld` and `M24Core.crowd` use them, and
  the city and beach specs total 48 pedestrians.
- **Cars and character**: shorter Harbor Sedan body and cabin with hood/trunk
  taper and tumblehome; lower raked coupe cabin; lighter reflective glass;
  larger broken lamps; single overlapping SUV roof dent; painted torn bumper
  cover with edge rims and fold creases; thicker arms and legs in M9 skinning.
- **Snapshots**: `M33SnapshotCatalog` defines 254 shots: all 230 M32 shots
  unchanged, 15 new M33 3D shots `m33_230_*` to `m33_244_*`, and 9 new M33 UI
  shots `m33_245_*` to `m33_253_*`.
- **Changelog**: `M33ChangelogRules` and `Tools/check_changelog.py` require
  every version from 1.0.0 to 1.23.0, build 35, a dated CI run log and the
  `### Build log v1.23.0` section.

## 25. M37 Layout, Control Hooks and AAA Graphics Pass

- **Version and release**: `M37Version` defines 1.27.0 build 39, tag `v1.27.0`,
  `Vice_v1.27.0.ipa` and `Vice_v1.27.0_screenshots.zip`; `M13Version` and
  `M33Version` forward to it. `M37ReleaseRules` checks 324 offscreen shots and
  the v1.27.0 asset names.
- **Catalog**: `M37SnapshotCatalog` keeps all 300 M36 shots unchanged and adds
  24 feature shots (`m37_300_*` to `m37_323_*`) across six conditions (day,
  goldenHour, dusk, night, rain, wetNight) and four districts.
- **Layout**: `M29HUDViews.swift` centers the main menu logo and button
  stacks; `GameViewController.swift` hides gameplay HUD chips under modals;
  `PhoneMenuView.swift` separates the title, status row and tab bar;
  `GraphicsSettingsOverlay.swift` uses a real `UIScrollView` with sticky
  title/DONE, 44 pt tappable rows and unscaled switches.
- **Control hooks**: `btn_run`, `btn_sprint`, overlay switches and the master
  slider check their real handlers and report `hook-ok`; the driver gives the
  375 pt device its own full time budget and the 393 pt shots cheap frame
  grabs.
- **Graphics**: `Shaders.metal` adds `fxaaVertex`/`fxaaFragment` edge AA;
  `Renderer.swift` tone-maps into an offscreen LDR target and runs FXAA on
  Medium/High/Ultra (`GraphicsQuality.usesFXAA`), while Low stays direct.
  Night clearcoat reflection weights, wet-night puddle boost and rain ripples
  are raised; `SkyPresets.swift` adds `goldenHour`.
- **Snapshots and docs**: `Tools/M23Snapshots/main.swift` runs the FXAA pass
  and writes the 324-shot archive; `Tools/make_m23_contact_sheet.py` includes
  `m37_*.png`; `docs/CI-FAILURES.md` holds the merged CI rows; `Tools/check_changelog.py`
  gates 1.27.0 build 39.

## 24. M36 Cloud UI Test and Visible Fixes

- **Version and release**: `M36Version` defines 1.26.0 build 38, tag `v1.26.0`,
  `Vice_v1.26.0.ipa` and `Vice_v1.26.0_screenshots.zip`; `M13Version` and
  `M33Version` forward to it. `M36ReleaseRules` holds the release checks
  (300 offscreen shots, 500-10,000 UI shots, 60-minute job cap, 39 assets);
  `M36FixRules` and `M36UIRules` hold the visual fix constants and the
  required screens and controls.
- **Engine core**: `Vice/Core/M36Core.swift` adds `M36FixRules`, `M36UIRules`,
  `M36LaunchOptions` (`-m36uitest`, scenario, quality, screen, time, district,
  wanted, damage, in-car, roadblock and first-run flags) and
  `M36SnapshotCatalog` (300 shots: 276 3D plus 24 UI, with 12 new
  `m36_288_*` to `m36_299_*` shots after the M35 history).
- **Cloud UI test**: `.github/workflows/ui-test.yml` builds the simulator app
  on the arm64 `macos-15` runner, runs `Tools/m36_ui_test.py` with one device at a time
  (`--sequential`) and uploads `ui-shots`,
  `ui-test-report.json` and `ui-test-report.md`. The driver launches the app
  with `xcrun simctl launch`, writes control commands to
  `Documents/m36_cmd.json` in the simulator app container, reads the app's
  on-screen layout dump `Documents/m36_dump.json` (UIKit frames, texts,
  control values and clipped-text flags) and asks the app for an in-process
  frame grab: `Renderer.draw` blits the finished Metal drawable into a shared
  texture when `M36FrameGrab` has a pending sequence, and `m36DeliverShot`
  composites the UIKit overlay layers, writes `Documents/m36_shot_<seq>.jpg`
  and the driver resizes it to a 960x432 PNG (with `xcrun simctl io
  screenshot` as fallback). The app-side link lives in an extension of
  `GameViewController.swift` (`M36UILink`); it triggers the real UIButton,
  UISlider, UISegmentedControl, UISwitch, M33SwitchControl, move-stick,
  camera-orbit and zoom handlers. `GameViewController.swift` also applies the
  launch options, latches hold buttons for screenshots and exposes
  accessibility identifiers on HUD, pause, settings, graphics overlay, phone
  and first-run controls.
- **Shaders and renderer**: `Shaders.metal` cleans car glass (reflection
  composite, SSAO and SSGI skipped, up-vector cubemap reflection, damped lamp
  specular, clearcoat zero), calms night red paint, lifts face contrast, and
  darkens sidewalks with larger calmer slabs. `Renderer.swift` gates the
  separate hanging bumper and seeds UI test scenarios (`applyUITestScenario`).
- **Meshes and characters**: `CityMeshesM6.swift` rebuilds the police roof
  bar; `CityMeshesM35.swift` lightens the broken lamp recess;
  `CityMeshes.swift` breaks long window strips with floor bands and
  pilasters; `CityMeshesM5.swift`, `CityMeshesM32.swift` and `M32Core.swift`
  round the coupe and sedan; `M9Skinning.swift` and `CharacterRig.swift`
  rebuild hands, fingers and idle arm pose.
- **Snapshots and docs**: `M36SnapshotCatalog` keeps all 288 M35 shots
  unchanged and appends 12 new close-ups for 300. `docs/CI-FAILURES.md`
  records failed cloud runs; `Tools/check_changelog.py` gates 1.26.0 build 38.

## 23. M35 Graphics Overhaul Phase 2 and Visible Fixes

- **Version and release**: `M35Version` defines 1.25.0 build 37, tag `v1.25.0`,
  `Vice_v1.25.0.ipa` and `Vice_v1.25.0_screenshots.zip`; `M13Version` and
  `M33Version` forward to it. `M35ReleaseRules` holds the release checks
  (288 shots, 39 assets).
- **Engine core**: `Vice/Core/M35Core.swift` adds `M35RoofRules`,
  `M35HeadlightRules`, `M35BumperRules`, `M35QualityProfile` (Low unchanged,
  Medium/High Phase 2), `M35Probe`/`M35ProbeTable`/`M35ProbeRules`,
  `M35LightShadowTable`/`M35ShadowRules`, `M35PostUniforms`/`M35PostRules`,
  `M35GIUniforms` and `M35SnapshotCatalog` (288 shots).
- **Shaders and renderer**: `Shaders.metal` adds the M35 tables, local shadow
  sampling in `meshFragment`, GI/fog/light-shaft composite in
  `toneMapFragment`, `m35GIKernel` and `m35GIBlurKernel`. `Renderer.swift` and
  `Tools/M23Snapshots/main.swift` add four 256 px local shadow tiles, half-res
  GI gather/denoise, probe table and post uniforms; Low skips all new passes.
- **Meshes and characters**: `CityMeshesM35.swift` holds `addM35Pillar`,
  `addM35RoofShell`, `addM35Greenhouse`, `addM35HeadlightCluster`,
  `addM35BrokenLamp` and `addM35HangingBumper`; every cabin car uses the closed
  roof; `M9Skinning.swift` adds the tailored police duty uniform.
- **Snapshots**: `M35SnapshotCatalog` defines 288 shots: all 278 M34 shots
  unchanged at the front plus 10 new M35 shots `m35_278_*` to `m35_287_*`.
- **Changelog and docs**: `Tools/check_changelog.py` requires every version
  from 1.0.0 to 1.25.0, build 37, a dated CI run log and
  `### Build log v1.25.0`.

## 22. M34 Vice Engine graphics Phase 1

- **Version and release**: `M34Version` defines 1.24.0 build 36, tag `v1.24.0`,
  `Vice_v1.24.0.ipa` and `Vice_v1.24.0_screenshots.zip`; `M13Version` and
  `M33Version` forward to it. `M34ReleaseRules` holds the release checks
  (278 shots, 39 assets, 420 MB zip cap).
- **Engine core**: `Vice/Core/M34Core.swift` adds `M34FrameRing` (3-slot
  triple buffering), `M34ResourceTable` (28 material slots, 3 frame slots,
  16-light table, argument-buffer fallback), `M34EngineMath` (ACES, AgX,
  cluster index), `M34ClusterRules` (16x9 tiles x 6 slices, 16 lights max),
  `M34QualityProfile` (Low: 8 lights/cubemap/ACES, Medium: 12 lights/AgX/flake/
  SSR, High: 16 lights/soft shadows/probes) and `M34LightRig`.
- **Shaders and renderer**: `Shaders.metal` adds `M34LightTable` buffer 3,
  clustered dynamic lights (warm lamps, neon, headlights, police bars),
  `m34AgxToneMap`, wider soft PCF on medium/high, procedural city/neon
  clearcoat glow, SSR composite on paint/glass, boosted wet-road reflections,
  blended flag-32 glass (`m34GlassFragment`) and soft alpha smoke billboards
  (`m34SmokeVertex` / `m34SmokeFragment`) with soft radial falloff and low emission.
  `Renderer.swift` adds `glassPipeline`, `smokePipeline`, `m34SmokePuffs`,
  damaged body prototype selection and the `M34LightRig.build` light table;
  Low skips the glass and clustered light paths.
- **Gameplay**: `Vice/Core/M34Gameplay.swift` adds `M34HandlingRules` (throttle
  ramp, brake boost/ABS trim, speed-sensitive steering lock, auto-centering,
  grip/downforce, stability assist, softened collisions, headless
  `runSelfTest`), `M34PursuitRules` (ahead/behind spawns, closing, ram/PIT,
  boxing, roadblocks, officer deploy, `closingCheck`), `M34DentRules`
  (deformed body/roof prototypes), `M34DamagedVariant`, `M34CrackPlacement`
  and `M34ChangelogRules`.
- **Meshes**: `CityMeshesM34.swift` holds `addM34HangingBumper` (one attached
  crumpled cover with torn edge and dark cavity), `addM34BrokenLamp` (dark
  housing, reflectors, lens frame, angular shards), `addM34GlassCrack` and
  `addM34GlassShattered`; `CityMeshesM5`/`M32` add `dented` variants, flag-32
  tinted glass and a dark cabin interior; `M9Skinning` thickens arms, legs,
  elbows, knees and hands.
- **Snapshots**: `M34SnapshotCatalog` defines 278 shots: all 254 v1.23.0 shots
  unchanged at the front plus 24 new M34 3D shots `m34_254_*` to `m34_277_*`
  (smoke close day/night/crash, dent close-ups, bumper/headlight, glass/paint
  reflections, night lights, wet road, police chases at wanted 2/4/6 and
  handling frames). `Tools/M23Snapshots/main.swift` renders soft smoke
  billboards, the glass pass, damaged prototypes and the M34 light table.
- **Changelog and docs**: `M34ChangelogRules` and `Tools/check_changelog.py`
  require every version from 1.0.0 to 1.24.0, build 36, a dated CI run log and
  `### Build log v1.24.0`.
