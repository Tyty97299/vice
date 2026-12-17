Unsigned Vice 1.18.0 (build 30), built by GitHub Actions on a macOS runner on top of v1.17.0.

M28 quality pass:
- Shared-code quality pass: all fixes live in the shared shaders, renderer, character builder, city meshes and M28 assets the iPhone app uses; the snapshot harness renders through the same passes.
- Characters: continuous swept torso-to-shoulder-to-arm surface per side with sloped shoulders, rounded deltoids, fitted sleeves and taper to wrist; varied per-NPC idle poses (arm bend, wrist relax, foot forward, hip shift, torso and head turn); sculpted single-surface head with brow ridge, eye sockets, nose, cheekbones, jaw/chin and ears; M28 face atlas (High 2048x1024, Low 1024x512) with clear sclera, iris, pupil, catchlight, upper lid, lashes, soft thin brows and skin-tone lips; rounded neck and folded collar; sharper layered hair; thicker tapered fingers.
- Cars: circular wheel wells with a deep dark inner well, painted rolled lip and tyres seated inside the bodywork; smoother sedan, coupe and SUV/pickup bodies with beltline, A/B/C pillars, bumpers, grille, lenses, mirrors, handles, center caps, creases and clearcoat.
- Shoreline and skyline: curved shared waterline in geometry and shader, smooth band-free sand, thin lacy foam edge, damp sand, calmer mid-water glint, stronger distance haze and 20 varied skyline silhouettes with dimmer windows.
- Night: soft night shadows with a visibility floor (no hard diagonal wedges), higher ambient, wider warm pools and warm lamp fill on people and nearby surfaces.
- Tide Mart: subtle additive glass panes, slim mullions and frames, clear door handle, finished daytime front and a round ribbed metal bin with a domed lid in place of both red boxes.
- Sidewalk: warm grey concrete with slab joints, stains, patches and aggregate.
- Snapshot catalog: 174 offscreen Metal pictures (1280x720) - the first 172 M27 shots unchanged under m28_ ids plus 2 close-ups (character head and shoulders 1.2 m, shoreline foam at ground level) - plus contact sheet and manifest in the zip.
- Changelog and release: CHANGELOG.md logs every v1.18.0 CI run and fix; Tools/check_changelog.py gates it. Version 1.18.0 build 30, 77 Swift files (12 App, 46 Core, 19 Renderer).

All earlier milestones remain through M27.

Self-test: M1 to M28 checks including the M13.1 layout source-order check, M28 quality/shared fixes/174-shot catalog/changelog checks and the 77 Swift file map.
