# Vice — Game Plan

**Working title:** Vice  
**Platform:** iPhone, iOS 18.0 minimum, iPhone 15 Pro (A17 Pro) and newer as the reference device  
**Stack:** Swift + Metal 3, on-device only, no server and no runtime network  
**Status:** v1.13.0 (build 25), M23 full PBR, ACES and golden-hour polish. The M1–M23 milestones are implemented and checked by the headless self-test.

**Changelog rule:** every CI run and every fix must add a dated line under the current version's `### CI run` section in `CHANGELOG.md`. `Tools/check_changelog.py` gates the workflow, and `M23ChangelogRules` validates the same requirements in the self-test. Backfill older releases as far as history allows; never delete a recorded CI run.

## 1. Vision

**Vice** is an original third-person open-world crime game set in **Marisol**, a
fictional coastal city, in the summer of **1987**. You play **Nico Vela**, a
former boat mechanic who returns home to save his family's fading art-deco
motel. One favor for a pirate-radio DJ pulls him into the smuggling economy that
built the skyline, and every job makes it harder to walk away clean.

The feeling: heat and neon, salt air and engine noise, and a city that keeps
moving when the player stands still. Park a convertible on the seawall, turn on
the radio, watch the sun drop into the bay, and Marisol should feel like a
place.

**Pillars**

1. **A city that lives without you.** Traffic obeys signals, pedestrians have
   errands and moods, storms roll in, and small street stories happen whether
   or not the player is watching.
2. **Sun-bleached 1987.** Art-deco hotels, chrome, pastel stucco, neon, palm
   shadows, wet asphalt, and an original synth/freestyle soundtrack.
3. **Crime has consequences.** Police respond to what witnesses and cameras
   report, not to a magic counter.
4. **Made for a phone.** Landscape, two thumbs, clear controls, short mission
   beats, no network.
5. **Premium visuals at 60 fps.** HDR, strong art direction, and hardware
   ray-traced reflections on A17 Pro, with a clean fallback when unsupported.

**Originality.** Vice is not a port, clone, or fan project of any existing
game, and is not affiliated with any publisher. The city, map, story, cast,
scripts, missions, brands, radio stations, art, and audio are original. Shared
genre ideas (open city, radio, wanted system) get our own names, rules, and
expression. No real logos, lyrics, celebrities, or trademarked vehicles.

**Setting and cast**

- **Marisol** sits on a barrier island on the fictional Azul Coast. Hotel
  owners repaint every season, the port moves more boxes than customs can
  count, and investors want the beachfront blocks for towers.
- **Nico Vela**, 26, comes home to find the **Hotel Lucerna**, his family's 1949
  motel, three payments behind. His brother **Tavo** has vanished with a ledger
  of Coral Syndicate payoffs.
- **Lola Reyes** hosts the midnight show on pirate station **Luna 98.7**. Her
  first favor for Nico (delivering a tape) pulls him into the story.
- **Dario Voss** runs Voss Marine and Coral Syndicate. **Margo Castel** owns the
  rival Casa Miramar hotel and partners with Voss. **Det. Iris Bell** is the
  vice-squad detective nobody owns. **"Papi" Oso** runs the garage behind the
  Lucerna.

**Loop and progression.** Take a job → prepare (vehicle, route, timing) → do it
→ escape the response → get paid → reinvest in the Lucerna, garage, and
safehouses. The long arc restores the motel room by room and gathers evidence
against Coral. No accounts, ads, in-app purchases, energy timers, or loot
boxes. Tone: stylish crime drama with dark humor, no torture-for-fun, no
exploitation of minors, no real-world hate speech.

## 2. World Design: Marisol

**Scale.** About **3.4 km × 2.4 km** playable (compressed for phone
traversal), a barrier island with a bay on the west and open sea on the east,
plus a residential key and hills. Streaming grid: 250 m cells (about 14 × 10),
with smaller sub-chunks in dense Deco Row. Verticality is limited to hero
rooftops, a parking garage, the radio-mast hill, and a port crane set piece.

| District | Feel | Main gameplay |
| --- | --- | --- |
| **Playa Coral** | Wide public beach, lifeguard towers, volleyball, pier, pastel beach clubs. | Beach safehouse, boat launch, sand races, driving tutorial. |
| **Deco Row** | Hotel strip on **Boulevard del Sol**: 1930s–40s art-deco hotels in white, coral, mint, pink; neon, cafés, crowded sidewalks. Hotel Lucerna and Casa Miramar. | Story hub, restoration, valet jobs, nightlife, dense crowds. |
| **La Palmera** | Commercial spine: diners, record and pawn shops, cinema, garages, Luna 98.7 studio. | Car mods, fence economy, deliveries, studio missions. |
| **Puerto Claro** | Container port, fish market, boatyards, warehouses, rail spur. | Smuggling, crane and forklift set pieces, boat chases. |
| **Cayo Azul** | Wealthy residential key across a long causeway; mansions, yacht club, quiet streets. | Heists, high-value car theft, Voss's marina. |
| **Altos de Mar** | Winding hill roads, villas, lookouts, radio mast, small hillside neighborhood. | Hill climbs, drift roads, radio-mast mission, sunset views. |

**Roads.** Four arterials (Boulevard del Sol, Avenida Central, Ruta del Puerto,
the Causeway), 2- and 4-lane streets, timed intersections, a few one-way
downtown streets, Deco Row alleys, a port service loop, Altos dirt
switchbacks, and a beach access ramp. Skyline landmarks (Lucerna sign, port
cranes, radio mast) let players navigate by sight.

**Time, weather, water.** A full day takes 24 real minutes; sunrise near 06:00,
sunset near 19:30, long golden hour, missions can pin time. Weather: clear,
hot/hazy, overcast, tropical downpour, thunderstorm. A global wetness value
drives puddles, darker asphalt, lower roughness, wipers, tyre spray, umbrellas.
Sea uses Gerstner-style waves, calmer bay water, wakes, foam, sun glitter.
Neon and window lights, street lamps, and exposure follow the sun.

**What makes it feel alive**

- **Pedestrians:** each has a schedule slice, mood, group, destination, and
  reactions (look, stop, film, flee, hide, help, report). They notice loud
  behavior, weapons, sidewalk driving, and being followed.
- **Traffic:** lanes, signals, following distance, gap acceptance, honking,
  swerving, stalls, drivers arguing after a fender-bender, abandoned wrecks that
  block a lane until cleared or streamed out.
- **World director:** schedules visible ambient events in loaded cells: a radio
  reporter's live shot, a beach pickup game, a delivery van double-parked with
  hazards on, a police stop, a marina engine trouble, a busker with a crowd.
- **Living backdrop:** neon flicker, changing hotel signs, boat wakes, moving
  palm shadows, gulls, distant causeway traffic, weather fronts.
- **Radio as a character:** original stations with invented ads, call-ins, and
  news that comments on what the player did.

**The Scanner (crime and police).** A witness-driven response system, not a
single star counter. A crime creates an incident with location, type,
description, duration, and witnesses/cameras that can report it. Pedestrians
have line of sight, reaction delay, and willingness to report (run, freeze,
hide, film, call from a payphone). Shop, bank, hotel, and traffic cameras file
reports when powered. Reports drive three signals: **description confidence**,
**patrol proximity**, and **evidence**. Dispatch escalates through **Patrol →
BOLO → Pursuit → Lockdown** and cools when reports stop. Police patrol, respond,
pursue with boxing manoeuvres, set roadblocks on arterials, search a visible
area, and disengage when the trail is lost. Officers use rules of engagement;
lethal force is a last resort. Counterplay: change clothes or cars, use alleys,
break line of sight, disable cameras quietly, lie low at a safehouse, or pay a
lawyer.

**Radio (all original).** Six stations: **Luna 98.7** (synth-pop/freestyle, Lola
at night), **Costa Beat 104.2** (Latin freestyle/boogie), **The Deuce 92.1**
(rock/new wave), **Marea Azul 88.5** (bolero/Latin jazz), **Voz de Marisol
1010 AM** (talk, ads, news), and **Tape Deck** (player's cassette of original
instrumentals). Invented brands include Sol Bebida, Vela Motors, Palma
Airlines, Café Faro, Tienda Ola, and Hotel Lucerna.

**Interiors and missions.** Hand-authored interiors for the first vertical
slice: Lucerna lobby/bar/pool/roof sign, Luna 98.7 studio, Papi Oso's garage,
Casa Miramar lobby and ballroom, a La Palmera diner, pawn shop, Nico's
apartment, port warehouse and customs office, police precinct lobby. Story:
three chapters, about 20–24 missions, with 8–10 short side-story chains. The
final choice is to take Voss's deal, sell the ledger, or broadcast it on Luna
98.7. Repeatable hustles (valet, van delivery, boat trials, dune races, taxi
shifts) last 3–6 minutes. Collectibles: neon sign photos, cassettes, postcards.

## 3. Touch Controls

**Principles.** Landscape only. Left thumb moves/steers, right thumb
looks/acts; no three-finger actions. Targets are at least **56 pt** visible with
a **64 pt** hit area inside the safe area. Controls are contextual: no gun
button while driving, no Exit button at speed. Driving assists are on by
default. Every control has haptics. Reduce Motion, Reduce Transparency, larger
text, and controller input are supported. Menus use the owner's iOS 26
liquid-glass style with material fallbacks on iOS 18–25.

**On foot**

- **Left thumb:** floating stick wherever the thumb lands in the lower-left
  third. Full tilt sprints; double-tap dodges/rolls.
- **Right look:** drag the right half of the view to turn the camera, with a
  small dead zone.
- **Context button:** one main button shows the useful action (Enter car, Talk,
  Pick up, Open, Cover, Vault, Holster). Long-press shows secondary actions
  (pull driver out, break window).
- **Aim/attack:** raises the weapon and enters aim mode; drag to aim, tap to
  fire. Without a weapon it is a melee tap. Long-press opens the weapon wheel.
- **Sprint, jump, cover, weapon, item:** compact buttons around the right thumb,
  hidden when not usable.
- **Phone/pause:** swipe down the top-left scanner chip for the in-game phone;
  the pause/map button sits top-right.

**Driving**

- **Steering:** wide horizontal bar in the lower-left; slide left/right for
  progressive steering, release to centre. One thumb can steer.
- **Throttle/brake:** large stacked Gas and Brake/Reverse pads on the right;
  Handbrake beside Brake. Optional auto-throttle holds speed until braking.
- **Context:** Exit when slow/stopped; Hijack when near another car. Dragging
  the view controls camera (near, far, cinematic, look-back for chases).
- **Radio:** top tuner chip opens a station wheel; swipe to change, long-press
  to turn off.
- **Assists:** traction control, steering assist, and an optional mission line
  on the road; all can be reduced or turned off.

**Boats.** Left steering bar, right vertical throttle (forward/neutral/
reverse), Handbrake becomes a trim/wake control. Docking uses the context
button near a mooring point. A short swim to the nearest surface uses one
button and a stamina ring.

**Aiming and combat.** Left stick strafes while the right thumb drags a soft
reticle; Fire sits under the right thumb. A light aim magnet pulls toward the
nearest target in a cone and can be dragged off. Tap a target chip or flick the
reticle to switch targets. Cover has a context button and stick movement along
the surface. Optional gyro fine aim is off by default. Haptics: light taps,
heavier thuds for hits, crashes, and gunfire; no constant rumble.

**Map, phone, menus.** Map supports pinch zoom, drag pan, tap for waypoint,
long-press to clear. Pause shows one primary action (Resume) plus Map,
Missions, Garage, Phone, Settings. Pause is immediate and offline.

**Controllers and accessibility.** MFi, DualSense, Xbox, and Backbone pads use
standard mappings; touch controls hide when a pad is active. Remap and scale
touch buttons, mirror for left-handed play, adjust sensitivity, invert Y, aim
assist, camera shake, and motion blur. Colour-blind-safe markers use shape plus
colour; subtitles have size and speaker labels; reduced motion removes shake
and head bob; reduced transparency uses opaque panels. There are no
shake-the-phone QTEs. Gyro is opt-in.

## 4. Technical Architecture

### 4.1 Platform and app shape

Swift (first pass compiles in Swift 5 language mode for a low-risk scaffold;
new systems use value types and explicit isolation so Swift 6 migration is
incremental). Metal 3 for rendering. UIKit for the game view, HUD, and touch
controls; SwiftUI for menus, settings, and phone later. Apple frameworks only
at runtime (Metal, MetalKit, MetalFX, QuartzCore, UIKit, SwiftUI, AVFoundation,
GameController, os). No third-party SDKs, analytics, ads, or networking
entitlements. iPhone-only target (`TARGETED_DEVICE_FAMILY = 1`), iOS 18.0
deployment, bundle `com.tyty97299.vice`.

### 4.2 Frame loop and budgets

- Fixed 60 Hz simulation for physics, vehicles, AI decisions, and gameplay;
  rendering interpolates transforms between sim states. A late frame catches up
  at most two steps and drops the rest, avoiding a spiral.
- `MTKView` at `preferredFramesPerSecond = 60` for the first pass. M1 evaluates
  `CAMetalDisplayLink` with a 60 fps preferred range for precise pacing.
- **Targets (to be measured on the reference iPhone):**

| Stage | Target |
| --- | --- |
| Game/sim/AI/physics (CPU) | ≤ 5.0 ms |
| Render submission (CPU) | ≤ 3.0 ms |
| Scene, shadows, SSAO, lighting, transparency (GPU) | ≤ 7.5 ms |
| RT reflections on A17 Pro (GPU) | ≤ 2.0 ms |
| Bloom, tone map, upscale, UI (GPU) | ≤ 1.5 ms |
| Headroom | ≥ 2.0 ms |
| **Total** | **16.67 ms (60 fps)** |

- **Measurement now:** `FrameMetrics` records callback-to-callback intervals
  and reports FPS, mean interval, and worst interval once per second. The HUD
  shows FPS and mean interval; the same values log via `os.Logger`. These are
  frame intervals, not GPU execution times. M1 adds GPU timestamps, signposts,
  pass labels, and Metal System Trace capture notes.
- **Governor:** if the interval stays above 18.5 ms for a second, step down RT
  resolution/ray count, SSAO resolution, shadow cascades, crowd density, then
  render scale. Step back up only after a stable window.

### 4.3 Renderer

**Frame graph.** Passes declare attachments, formats, load/store actions, and
whether they are memoryless; unused passes are skipped.

| # | Pass | Resolution | Format | Purpose |
| --- | --- | --- | --- | --- |
| 1 | Sun shadow cascades | 2048 / 1536 / 1024 | depth32 | Fit to camera frustum, texel snapping, cached when static. |
| 2 | Depth prepass (opaque) | render scale | depth32 | Optional; depth + normals for SSAO/RT. |
| 3 | SSAO | half-res | R16F/RG16F | 16–24 samples from depth/normals, depth-aware blur. |
| 4 | HDR scene / forward+ | render scale | RGBA16Float | Sky, opaque PBR, clustered lights, SSAO, fog, water, emissives. |
| 5 | RT reflection composite | quarter/half-res rays | RGBA16Float | A17 Pro only; masked reflections. Fallback: SSR + probes. |
| 6 | Transparency | render scale | RGBA16Float | Glass, water surface, particles, neon cards. |
| 7 | Bloom | 6 mips from half-res | RGBA16Float | 13-tap downsample with Karis average, 9-tap tent upsample. |
| 8 | Tone map + finalize | drawable | BGRA8 sRGB or EDR | Exposure, ACES, grade, UI composite, encode. |

- **PBR and lighting.** Metallic-roughness workflow: base colour, tangent-space
  normal, packed ORM (AO/roughness/metallic), emissive, optional height for hero
  facades, global wetness. Shading uses GGX NDF, Smith-Schlick geometry,
  Schlick Fresnel, Lambert diffuse. One sun/moon directional light; 24–32 local
  lights per cluster (street lamps, neon, headlights, muzzle flashes, emergency
  lights) binned into a screen-tile × depth cluster grid. Sky IBL follows time
  of day; reflection probes are baked per district and hero location. Fog:
  analytic height/distance, sun in-scatter, rain sheets; froxel volumetric only
  if profiling leaves room.
- **Cascaded shadows.** Three cascades at 2048/1536/1024 on A17 Pro (two and
  lower on fallback), 300–450 m far range, texel snapping, PCF 3×3 with
  normal-offset bias. Static cascades re-render only when the sun snaps, the
  camera crosses a cascade boundary, or dynamic casters enter; vehicles,
  characters, and near palm trunks cast in a dynamic pass. Far fronds use
  shadow proxy cards.
- **SSAO.** Half-res depth + normals, 16–24 samples at two radii, interleaved
  gradient noise, depth-aware bilateral blur. Output multiplies indirect
  diffuse and specular occlusion only, never direct light or emissive. Fallback:
  8 samples, simpler blur. Debug views show raw and blurred AO.
- **HDR, bloom, tone mapping, EDR.** Lighting stays scene-linear in
  `RGBA16Float`; sky values reach 4–5 and neon 4–8. M1 adds GPU histogram auto
  exposure with slow adaptation and flash/lightning clamps (first pass uses
  fixed exposure 1.0). Bloom thresholds in HDR, Karis-averages to prevent
  fireflies, upsamples with a tent filter, composites before tone mapping. ACES
  (already in the first pass) runs once at the end. EDR is opt-in: `CAMetalLayer`
  with `wantsExtendedDynamicRangeContent = true`, extended-linear colour space,
  `CAEDRMetadata` or custom headroom clamp, clean SDR output at headroom 1.0.
  Colour grade (lift/gamma/gain, saturation) runs before encoding; UI is
  composited after display encoding.
- **Hardware ray-traced reflections (A17 Pro, M2).** At launch, check
  `MTLDevice.supportsFamily(.apple9)` and `MTLDevice.supportsRaytracing` (both
  already in `DeviceCapabilities.swift`). Use RT only when both are true and the
  player has not disabled it; otherwise use the fallback. The HUD and settings
  report the real state. Static city chunks build BLAS on stream-in; dynamic
  BLAS for vehicles, boats, and characters are refit/rebudgeted each frame. Use
  Metal's intersector object API and small, separate intersection functions,
  with a compact ray payload (distance + IDs) to reduce scratch-memory traffic.
  Trace only where a material mask says reflective (puddles, wet asphalt, glass,
  car paint, chrome, polished floors); quarter-res jittered rays, temporal
  reprojection, spatial roughness blur, SSR/probe blend near screen edges.
  Budget: one primary ray per masked pixel at quarter-res, optional second ray
  for hero car paint; target ≤ 2.0 ms GPU, to be measured on device. Quality:
  Off, Auto, High (default on A17 Pro). **Fallback always available:** SSR,
  parallax-correct reflection probes, analytic sky/sun reflection, wet gloss.
  The art must look good without RT so the game is first-class on other devices
  and when RT is off. RT runs on the HDR scene before bloom and tone mapping.
- **Anti-aliasing and upscaling.** First pass: native resolution, no AA. M1
  evaluates MSAA 2× in tile memory versus FXAA/SMAA, then TAA/MetalFX temporal
  upscaling at 0.75× once motion vectors exist, checking UI sharpness and
  reflection stability.
- **TBDR rules.** Private render targets; memoryless depth/MSAA attachments
  where allowed; never store/reload tile-only data; batch small draws; no empty
  encoders; no per-frame pipeline or texture creation; ASTC + mipmaps for
  textures; `MTLHeap` once allocator cost shows up. No per-frame
  `waitUntilCompleted`. Streamed resources use `MTLIOCommandQueue`/fast
  resource loading on A17 Pro.
- **First-pass renderer in the repo.** `Renderer.swift` and `Shaders.metal`:
  (1) `skyVertex`/`skyFragment` draw an analytic HDR sunset (gradient, striped
  sun disc, halo, ocean, glint path, horizon haze) with a full-screen triangle;
  (2) `meshVertex`/`meshFragment` draw a procedural 8-sided stepped art-deco
  beacon from `ProceduralMesh.swift` using GGX/Schlick PBR, warm key, sunset
  rim, hemisphere ambient, analytic env reflection, and emissive neon belts;
  (3) `toneMapVertex`/`toneMapFragment` apply ACES from the `RGBA16Float` scene
  target to a `.bgra8Unorm_srgb` drawable. Two passes, one command buffer, one
  depth target, no per-frame target allocation after resize.

### 4.4 World model: ECS plus a small render scene graph

Simulation is a lightweight custom **Entity Component System** in Swift.
Entities are `UInt32` indices with generation counters; components are small
structs in contiguous typed storage (transform, motion, renderable, collider,
health, vehicle, pedestrian, AI state, light/audio emitter, mission tag, stream
cell); systems are deterministic functions over queries in a fixed order.

- **Why ECS:** thousands of props, 80 active vehicles, 200 pedestrians, lights,
  doors, spawners, and pickups fit naturally in SoA storage. Iteration is
  cache-friendly, simulation LOD and save snapshots are data-only, and there is
  no giant retained object graph to deallocate.
- **Scene graph:** a minimal transform/attachment tree for render nodes (a sign
  on a hotel, wheels on a car, a weapon in a hand). It holds no gameplay logic.
- **Threading:** the main thread owns input, window, and GPU submission. A
  fixed worker pool (3–5 workers tuned for A17 Pro's 6 cores) runs batched
  systems; writes are partitioned or command-buffered; no per-entity actor hops.
  The renderer consumes an immutable snapshot of draw items at the frame
  boundary.
- **Determinism:** seeded RNG streams per system and per cell; same-device
  repeatability for tests and replays.

### 4.5 Streaming and city chunks

- **Cells:** 250 m × 250 m, about 14 × 10, sub-chunks in Deco Row. A cell
  manifest lists static mesh ranges/LODs, collision data, road graph edges and
  lane connections, pedestrian graph, lights, probes, audio emitters, seeded
  spawn tables, and mission/interior links.
- **State:** a persistent layer stores player, missions, property, cash, parked
  vehicles, damage, and world flags. Unloading a cell writes a small diff for
  dynamic objects and frees CPU/GPU memory; static cells reload deterministically.
- **Loading window:** two-cell radius (about 750 m), velocity-biased prefetch of
  one extra cell ahead. Far districts use skyline impostors and low-detail
  shells.
- **Async I/O:** GPU resources via `MTLIOCommandQueue` (Metal 3 fast loading),
  collision/nav via a low-priority async queue. Assets are cooked compressed
  (ASTC textures, quantized/indexed meshes) and loaded pre-compressed.
- **Budgets:** resident streamed assets ≤ 450 MB on the A17 Pro tier; total
  footprint target ≤ 1.8 GB raster, ≤ 2.3 GB RT. Cap cache to a fraction of
  `recommendedMaxWorkingSetSize` (for example ≤ 35%); on a memory warning evict
  farthest cells and highest mips first.

### 4.6 Physics

A focused in-house module in Swift, running in the fixed 60 Hz step.

- **Static world:** per-cell triangle collision for hero surfaces, simplified
  boxes/convex hulls for buildings and props, a BVH per cell for broadphase.
  Render and collision meshes are separate assets.
- **Vehicles:** rigid body, four-ray suspension, simplified Pacejka-like tyre
  curves, engine/gearbox torque, brakes and handbrake, traction assist,
  aerodynamics, per-archetype centre of mass. Arcade handling with weight.
- **Boats:** rigid body, buoyancy samples, wave-height sampling, drag,
  propeller thrust, planing, wake emitters.
- **Characters:** swept capsule with step-up; simple ragdoll for knockdowns and
  get-up; no active ragdoll for every pedestrian.
- **Destruction:** bounded and authored: breakable signs, windows, crates, and
  mission props swap to prefractured pieces. Buildings do not collapse.
- **Budget:** active collision + vehicles ≤ 2.0 ms CPU; distant bodies sleep or
  use an abstract grid.

### 4.7 AI and simulation LOD

- **World director:** picks ambient events and population density by cell, time,
  weather, and scanner state, with cooldown budgets so events do not pile up.
- **Traffic:** lane graph and intersection reservations, IDM-style car following,
  MOBIL-style lane changes, signal phases, crosswalks, buses on routes, parked
  cars, and specials (taxis, vans, police).
- **Pedestrians:** sidewalk graph + crosswalks, goals from schedule and
  district, group walking, avoidance, velocity-driven animation; utility
  reactions (notice, look, film, startle, flee, hide, report, intervene).
- **Perception:** vision cones plus hearing radii for shots, sirens, crashes,
  and loud engines; perception events feed the Scanner and nearby AI.
- **Police:** patrol routes, dispatch, incident response, pursuit driving with
  boxing nudges, arterial roadblocks, foot pursuit, search of a generated area,
  de-escalation. Roles: patrol, traffic, detective; staffing scales with
  scanner level.
- **Missions:** hierarchical state machines/behaviour-tree-lite with explicit
  objectives, fail/retry, safe scripted moments, cell preload requests, pinned
  time/weather, actor spawning, and door locks. Missions never touch rendering
  directly.
- **Simulation LOD:** full (0–50 m, vehicles to ~90 m: perception, steering,
  animation, audio, collision); simplified (50–150 m: kinematic movement, cheap
  perception, fewer animation ticks); abstract (>150 m in loaded cells: lane/
  sidewalk counts, statistical arrivals, scheduled events, no meshes).
- **Targets:** 48 full pedestrians and 40 full vehicles near the player, 120
  simplified agents, 3,000 abstract agents; ≤ 3.5 ms CPU for AI in a busy frame.
  Tune on device.

### 4.8 Audio, save, and offline

- **Audio:** AVAudioEngine and AVAudioSession. 3D emitters with distance
  rolloff and cell-based occlusion; district/time/weather ambience beds (surf,
  gulls, traffic, port machinery, cicadas, rain, distant sirens); reverb zones
  for interiors, tunnels, port. Engine loops layer by RPM/load plus tyres, skid,
  impacts, horn, water slap. Radio stations are pre-rendered AAC; the score uses
  adaptive stems (explore, chase, standoff). Dialogue and barks are original and
  subtitled. About 12–16 active voices; mono emitters, stereo radio/music;
  ≤ 150 MB audio in memory; long tracks stream from the bundle.
- **Save:** versioned local file in Application Support, written atomically
  (temp → fsync → rename). Stores settings, profile, mission flags, Lucerna
  state, garage, cash, discovered places. Autosave on mission end, safehouse
  entry, and background. Small migration chain; no cloud sync.
- **Offline guarantee:** no network code, telemetry, accounts, remote config, or
  ads. No ATS exception. Everything, including radio, ships in the bundle.

### 4.10 Size, memory, thermal, and module layout

| Budget | Target | Hard limit |
| --- | --- | --- |
| Gameplay on iPhone 15 Pro | 60 fps | 16.67 ms frame |
| IPA download | 650–850 MB, aim under 1 GB | 4 GB ceiling |
| Installed size | ≤ 1.2 GB initial | 4 GB |
| Peak memory | ≤ 1.8 GB raster, ≤ 2.3 GB RT | OS limit; obey warnings |
| Thermals | Adaptive tier holds 60 fps after 20 min | No forced drain mode |
| Cold launch to interactive | ≤ 4 s on iPhone 15 Pro | 8 s |

Thermal governor watches frame interval and `ProcessInfo.thermalState`; steps
down at `.serious`, drops to fallback at `.critical`. Size controls: ASTC
textures (4–8 bpp), quantized meshes, compressed AAC/IMA4 audio, shared atlases,
LODs and impostors. The CI workflow checks `Info.plist`, `default.metallib`, and
`Assets.car` inside the app and logs IPA bytes.

**Planned layout:** `Vice/App` (lifecycle, view controller, HUD, touch),
`Vice/Renderer` (graph, passes, shaders, culling, meshes), `Vice/World` (ECS,
components, spatial index, time/weather, director), `Vice/Streaming`,
`Vice/Physics`, `Vice/AI`, `Vice/Missions`, `Vice/Gameplay`, `Vice/Audio`,
`Vice/UI`, `Vice/Support` (logging, math, save, RNG), `Scripts`, `docs`,
`Tools`. This pass has `App/`, part of `Renderer/`, and `Tools/`.

## 5. Asset Strategy

**Rule zero: everything is original.** Nothing is copied, traced, or ripped from
another game, film, photo, or brand. No real car badges, hotel names, radio
brands, music, or UI. Articles, trailers, and real architecture are used only
for high-level mood. No third-party downloads at runtime or build time.

- **Provenance ledger.** `docs/ASSETS.md` (M1) lists every shipped asset: ID,
  type, source (file or generator + version/seed), author/tool, ownership/licence
  note, and commit. CI checks it against the asset manifest. AI-assisted output
  is allowed only from original prompts, recorded, and human-reviewed for
  accidental trademarks, likenesses, or copied compositions.
- **Geometry (procedural + authored).** Original buildings and vehicles are
  built with in-house scripts and DCC tools (Blender headless Python for
  authored pieces; Swift/Python generators for roads, blocks, props, interiors).
  Sources or generators are committed. An art-deco kit (wall modules, curved
  corners, eyebrow ledges, fins, porthole windows, terrazzo steps, awnings,
  roof parapets, neon brackets) assembles unique hotels with hand-placed hero
  details on the Lucerna, Casa Miramar, and Luna 98.7. A street kit covers
  sidewalks, crosswalks, drains, meters, benches, payphones, lamps, signals,
  hydrants, palms, sea grape, planters, umbrellas, lifeguard towers, pier
  planks, docks, containers, cranes, and boats. 12–16 original vehicle
  archetypes carry invented brands (Vela Motors, Palma, etc.), with custom
  interiors for hero cars. Characters: Nico with 3 outfits, five main cast,
  six pedestrian archetypes with palette swaps, four officer variants, built
  from original rigs and textures. LOD budgets: hero car 35–60k triangles LOD0,
  8–12k LOD1, 1.5k LOD2; hero building modules 2–5k; pedestrians 12–20k LOD0,
  2k LOD1; props 50–2k. Collision proxies are separate and lighter. Units are
  metres, Y-up, right-handed, 1 unit = 1 m.
- **Textures and materials (generated).** In-house Python/numpy-style
  generators and shader bakes produce seeded PBR sets: stucco, terrazzo, tile,
  painted concrete, asphalt with aggregate/cracks, road markings, wetness masks,
  window grids, neon patterns, palm cut-outs, sand, water normals, container
  corrugation, fabric, and original sign decals. Base colour stays in a
  plausible albedo range with no baked lighting; metals use near-black diffuse;
  roughness spans 0.04–1.0; normals are tangent-space +Y (Metal). Cooked
  formats: ASTC (4×4 hero, 6×6/8×8 others), compressed normal maps, offline
  mipmaps, no runtime PNG/JPEG for world textures. Hero facades and cars keep
  unique sets; tiling surfaces blend two scales to hide repeats. Bounded decals
  cover puddles, oil, posters, original graffiti, and road wear.
- **Audio and music (original).** Five to six radio stations plus score,
  composed or synthesized for Vice with an offline toolchain (oscillators,
  samplers, effects) and/or original recordings; no commercial samples. Radio
  includes invented ads, IDs, news, call-ins, and Lola's show. SFX are
  synthesized or recorded for the project: layered engine loops, tyres, horns,
  impacts, glass, designed gunshots, original siren patterns, waves, gulls,
  rain, thunder, neon buzz, UI, footsteps, cloth, doors, and original dispatch
  chatter. Voice lines are original, performed by the owner or local synthesis,
  never imitating a real person. Long tracks stream; SFX are mono compressed.
- **UI and fonts.** System SF Pro for UI; optional original vector display
  lettering for the logo and in-world signs, documented. iOS 26 liquid glass
  behind availability checks, material fallbacks on iOS 18–25; this pass uses a
  blur material. SF Symbols or original vector glyphs. Tokens: neon pink, aqua,
  sunset orange, deep indigo, warm white, 4 pt grid, 22–32 pt radii, contrast
  checked over sky and neon.
- **Pipelines.** Small deterministic assets (icon, simple textures) come from
  `Tools/` scripts and stay text-only in git (the PNG is ignored and drawn in
  CI). Large cooked packs are built by offline scripts, split under 50 MB per
  file, validated by a manifest with content hashes, and committed; the build
  never fetches third-party art.

**Asset size budget (cooked).** City geometry + collision 140 MB; ASTC textures
260 MB; vehicles + characters 90 MB; radio/music/dialogue 160 MB; SFX 40 MB; UI
and misc 20 MB; acceleration structures/probes 30–60 MB. Total download target
~750–850 MB (under 1 GB, far below the 4 GB ceiling).

## 6. Research Notes

**GTA VI (Rockstar, released 19 November 2026 on PS5 and Xbox Series X|S; there
is no iOS version).** Credible coverage points to: reactive NPCs with individual
awareness, moods, schedules, and dynamic dialogue, who can surrender, stand off,
or fight when threatened ([GamesBeat](https://gamesbeat.com/rockstars-rob-nelson-explains-how-gta-vi-became-a-living-world),
[IGN](https://www.ign.com/articles/how-rockstar-made-every-npc-feel-alive-in-gta-6));
police tied to witnesses, CCTV, descriptions, and evidence rather than a magic
counter ([GamesBeat](https://gamesbeat.com/rockstars-rob-nelson-explains-how-gta-vi-became-a-living-world),
[Vice](https://www.vice.com/en/article/all-gta-6-features-game-informer/));
traffic obeying signals with consequences such as road rage, wrecks, tickets,
and impounding ([Vice](https://www.vice.com/en/article/gta-6-new-gameplay-features-details-revealed));
ambient events, local weather with storms and wet streets, day/night shifts,
and many enterable interiors ([Vice](https://www.vice.com/en/article/all-gta-6-features-game-informer/),
[The Verge](https://www.theverge.com/entertainment/1042629/gta-6-city-design));
and ray-traced reflections and GI as major realism contributors in trailer
analysis ([Eurogamer / Digital Foundry](https://www.eurogamer.net/digitalfoundry-2025-gta-6-trailer-2-tech-breakdown-incredible-realism-impressive-rt-astonishing-detail)).

**GTA Vice City (Rockstar, 2002).** The 1980s formula felt alive through varied,
chatty pedestrians and timing-independent interactions
([IGN](https://www.ign.com/articles/2002/09/24/the-artificial-intelligence-of-gta-vice-city),
[GameSpot](http://www.gamespot.com/articles/grand-theft-auto-vice-city-interaction-qanda/1100-2895857));
radio as world-building with many stations, talk, and invented ads — Dan Houser
called it "a world, not just a game level"
([GameSpot](https://www.gamespot.com/articles/grand-theft-auto-vice-city-talk-radio-qanda/1100-2895111),
[Rockstar](https://www.rockstargames.com/newswire/article/25o241181k338k/behind-the-scenes-in-grand-theft-auto-vice-citys-the-lab-part-2-.html));
and Miami-inspired art direction, lighting/filters, sunset/sea treatment, and
random street incidents ([IGN](https://www.ign.com/articles/2002/09/26/gta-vice-city-the-beauty-and-the-filth),
[IGN hands-on](https://www.ign.com/articles/2002/10/16/hands-on-grand-theft-auto-vice-city)).

**A17 Pro / Metal 3 practice.** A17 Pro has a 6-core GPU with hardware ray
tracing and mesh shading (Apple GPU Family 9, up to 4× faster RT than A16)
([Apple Newsroom](https://www.apple.com/newsroom/2023/09/apple-unveils-iphone-15-pro-and-iphone-15-pro-max),
[Tech Talk 111372](https://developer.apple.com/videos/play/tech-talks/111372),
[Tech Talk 111375](https://developer.apple.com/videos/play/tech-talks/111375)).
Use the intersector object API, small separate intersection functions, and
compact ray payloads; use RT selectively for reflections/GI/visibility rather
than layering it on every pass ([Tech Talk 111375](https://developer.apple.com/videos/play/tech-talks/111375),
[WWDC23 ray tracing](https://developer.apple.com/videos/play/wwdc2023/10128)).
Metal 3 adds fast resource loading (`MTLIOCommandQueue`), GPU binary
compilation, MetalFX, argument buffers, and mesh shading
([Discover Metal 3](https://developer.apple.com/videos/play/wwdc2022/10066/),
[Load resources faster](https://developer.apple.com/videos/play/wwdc2022/10104),
[Compile binaries](https://developer.apple.com/videos/play/wwdc2022/10102),
[MetalFX](https://developer.apple.com/documentation/metalfx)).
Budget about 16 ms on both CPU and GPU; profile with Metal System Trace and GPU
counters, remove mid-frame stalls, batch copies, avoid empty encoders, cache
shadows, and prefer stable 60 over fluctuating 120
([Improving performance](https://developer.apple.com/documentation/metal/improving-your-games-graphics-performance-and-settings),
[CAMetalDisplayLink](https://developer.apple.com/documentation/quartzcore/cametaldisplaylink)).
Keep lighting scene-linear HDR; do bloom/HDR effects in float16 before a single
tone map; avoid extra targets and use memoryless/tile memory on TBDR GPUs
([Modern rendering](https://developer.apple.com/documentation/metal/modern-rendering-with-metal),
[Tailor for TBDR](https://developer.apple.com/documentation/metal/tailor-your-apps-for-apple-gpus-and-tile-based-deferred-rendering)).
For EDR use `wantsExtendedDynamicRangeContent`, an extended-linear colour space,
RGBA16Float, and metadata or custom headroom clamp, with an SDR fallback
([HDR in a Metal layer](https://developer.apple.com/documentation/metal/displaying-hdr-content-in-a-metal-layer),
[Own tone mapping](https://developer.apple.com/documentation/metal/performing-your-own-tone-mapping)).
Apple publishes no fixed memory limit per iPhone; read
`recommendedMaxWorkingSetSize`, compress textures, use heaps/streaming, and
degrade on warnings ([Reducing memory footprint](https://developer.apple.com/documentation/metal/reducing-the-memory-footprint-of-metal-apps)).
Actual memory headroom, pass costs, and sustained fps on iPhone 15 Pro require
on-device profiling; no public figure replaces it.

**What we take / what we do differently.** Take simulation-driven aliveness,
radio world-building, weather as a look-and-play system, and reflection quality
as part of the art direction. Do not copy any specific character, mission, map,
UI, brand, or rule set; the Scanner, Marisol, cast, stations, and touch controls
are ours.

## 7. Milestones

Every milestone ends with an installable unsigned IPA from CI and a short note
stating what was measured and what was not.

| # | Name | Main work | Exit criteria |
| --- | --- | --- | --- |
| **M0** | **First Light** (this pass) | Repo, plan, Xcode project/scheme, Metal renderer with HDR sky, one lit PBR beacon, orbiting camera, ACES tone map, capability log, frame-interval HUD/log, script-drawn icon, GitHub Actions unsigned IPA and release. | CI green on `macos-26`; IPA artifact and release exist; bundle contains `default.metallib` and `Assets.car`. On-device install and readings still need the owner's iPhone. |
| **M1** | **Lighting core** | Frame graph, cascaded shadows, SSAO, bloom, auto exposure, EDR opt-in, MSAA/MetalFX evaluation, debug views, GPU timestamps, signposts. | Test scene shows shadows, AO, bloom, HDR/EDR, debug views; per-pass timings logged on iPhone 15 Pro; 60 fps target met or gaps documented. |
| **M2** | **Ray-traced reflections** | Static/dynamic acceleration structures, intersector pipeline, masked quarter-res rays, temporal/spatial denoise, composite, SSR + probe fallback, quality toggle and capability gate. | RT on/off comparison on wet street + chrome/glass; fallback clean; RT cost measured on iPhone 15 Pro (target ≤ 2 ms); no RT claims on unsupported devices. |
| **M3** | **Marisol slice and streaming** | Playa Coral + Deco Row blockout with art-deco kit, cell manifests, async streaming, hero car, on-foot controller, camera, collision, touch driving/walking. | Drive and walk across both districts with no loading screen; cells stream in/out; 60 fps target held; no missing collision on main roads. |
| **M4** | **A living city** | Traffic, schedule/reaction pedestrians, signals, time/weather, wetness, day/night, Scanner/police v1, ambient events, radio v1, audio foundation. | A 10-minute unscripted session shows traffic obeying lights, pedestrians reacting, a storm and sunset, a witness-driven police response, and original radio; budgets logged. |
| **M5** | **Vertical slice** | Three districts + two interiors, 4 main missions, 3 side stories, save/load, dialogue and mission camera, garage, Lucerna restoration, HUD/pause/map/settings. | New player completes 4 missions from a fresh install; save survives relaunch; no network; 60 fps and memory targets measured; original music/dialogue in place. |
| **M6** | **Content alpha** | Full six-district geometry, all main missions, side stories, boats/water, police expansion, full radio, weather set, crowds, weapons/vehicles, menus/phone/map, accessibility. | Critical path completable; no placeholder art on the main path; smoke run and manual playthrough logged; provenance ledger complete. |
| **M7** | **Performance, memory, polish** | Metal System Trace, GPU counters, thermal soak, memory warnings, loading times, size cuts, hitch and input-latency work, controller/accessibility pass, RT/fallback validation. | 60 fps sustained on iPhone 15 Pro in representative play; IPA under 1 GB; fallback clean; thermal governor verified; crash-free multi-hour session. |
| **M8** | **Beta / release candidate** | Bug burn-down, difficulty/economy tuning, final mix, final scripts, QA matrix, release notes, version tag and unsigned IPA. | Release-candidate IPA green in CI; known issues agreed; owner accepts the build. |

## 8. First-Pass Scope (M0) and Non-Goals

**Built now:** this plan; a compilable Xcode project with an HDR sky pass, one
lit procedural PBR mesh, orbiting camera, ACES tone mapping, glass HUD with real
frame stats and real hardware capability output, frame-interval logging;
original script-drawn icon; bundle metadata (landscape, iOS 18, iPhone-only);
GitHub Actions workflow that draws the icon, builds an unsigned IPA on
`macos-26`, checks the bundle, uploads the artifact, and attaches it to a
release.

**Not built now:** the city, districts, missions, characters, vehicles, touch
controls, traffic, AI, physics, audio, radio, saves; shadows, SSAO, bloom, auto
exposure, EDR, MetalFX, and ray-traced reflections (M1/M2). No claim is made
that 60 fps was measured on an iPhone; on-device profiling is still required.

## 9. Risks and Mitigations

| Risk | Mitigation |
| --- | --- |
| Scope of an open-world game | Vertical slice first; one compact city, 20–24 missions; systems over raw volume; installable IPA and milestone gate at every step. |
| 60 fps / thermals | Budgets from day one, TBDR-friendly passes, adaptive tiers, physical-device profiling, cheap fallback. |
| RT cost or noise | Masked materials only, quarter-res rays, temporal accumulation, ≤ 2 ms target, off switch, SSR/probe fallback, image comparison and per-pass profiling. |
| Memory pressure | Cache capped from `recommendedMaxWorkingSetSize`, compressed textures, cell diffs, warning eviction, Instruments runs. |
| CI-only verification gap | Install every milestone on the reference iPhone; HUD/logs show real device values; next pass adds on-device instrumentation. |
| Asset size creep | Budget table, ASTC, LODs, streamed audio, CI size report, compress/drop before adding. |
| Originality / legal | Written rules, provenance ledger, invented brands/cast, human review, no third-party downloads, no protected-work prompts. |
| Touch complexity | Two-thumb map, contextual buttons, large targets, assists, early playtests, controller and remap support. |
| Solo-owner signing limits | No push, App Groups, iCloud, or paid entitlements; local saves and on-device work only. |

## 10. Key References

- GamesBeat — GTA VI living world: <https://gamesbeat.com/rockstars-rob-nelson-explains-how-gta-vi-became-a-living-world>
- IGN — GTA 6 NPCs: <https://www.ign.com/articles/how-rockstar-made-every-npc-feel-alive-in-gta-6>
- Vice — GTA 6 features: <https://www.vice.com/en/article/all-gta-6-features-game-informer/>
- Digital Foundry — GTA 6 Trailer 2 tech: <https://www.eurogamer.net/digitalfoundry-2025-gta-6-trailer-2-tech-breakdown-incredible-realism-impressive-rt-astonishing-detail>
- IGN — Vice City AI (2002): <https://www.ign.com/articles/2002/09/24/the-artificial-intelligence-of-gta-vice-city>
- Rockstar — Vice City The Lab: <https://www.rockstargames.com/newswire/article/25o241181k338k/behind-the-scenes-in-grand-theft-auto-vice-citys-the-lab-part-2-.html>
- Apple Newsroom — iPhone 15 Pro: <https://www.apple.com/newsroom/2023/09/apple-unveils-iphone-15-pro-and-iphone-15-pro-max>
- Apple — Bring your high-end game to iPhone 15 Pro: <https://developer.apple.com/videos/play/tech-talks/111372>
- Apple — GPU advancements in M3 and A17 Pro: <https://developer.apple.com/videos/play/tech-talks/111375>
- Apple — Guide to Metal ray tracing: <https://developer.apple.com/videos/play/wwdc2023/10128>
- Apple — `supportsRaytracing`: <https://developer.apple.com/documentation/metal/mtldevice/supportsraytracing>
- Apple — Improving game graphics performance and settings: <https://developer.apple.com/documentation/metal/improving-your-games-graphics-performance-and-settings>
- Apple — Displaying HDR in a Metal layer: <https://developer.apple.com/documentation/metal/displaying-hdr-content-in-a-metal-layer>
- Apple — Tailor apps for Apple GPUs and TBDR: <https://developer.apple.com/documentation/metal/tailor-your-apps-for-apple-gpus-and-tile-based-deferred-rendering>
- Apple — Reducing Metal memory footprint: <https://developer.apple.com/documentation/metal/reducing-the-memory-footprint-of-metal-apps>
