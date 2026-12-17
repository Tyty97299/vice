Unsigned Vice 1.14.0 (build 26), built by GitHub Actions on a macOS runner on top of v1.13.0.

M24 update:
- Visual fidelity pass: all 11 flaws from the v1.13.0 screenshots are fixed in the shared shaders, renderer and city meshes the iPhone app uses; the snapshot harness renders through the same passes.
- Ground: one material cell per surface (dark worn asphalt, concrete/tan terrazzo sidewalk, warm beige sand, pale stone promenade, courtyard lawn); no 16-cell world atlas on the ground.
- Fog and clouds: fog density cut to 0.00055 by day (0.0010 night, 0.0012 rain, 0.85 Low tier scale) starting at 28 m; golden-hour/night fog colours follow M24FogRules; clouds are soft domain-warped fbm.
- Buildings: PBR stucco, concrete and stone facades with grime, darker shaded sides, framed reflective windows, storefronts, signs and awnings.
- Palms: green leaflet fronds on both sides and bark-panel trunks; the tall palm reuses the leaflet builder.
- Cars: darker rich clearcoat paints, dark glass, warm headlight and red taillight lenses, wheels, wheel arches and contact shadows.
- Night: bloom on streetlights, neon, headlights, taillights and lit shop windows; softer warm lamp pools; lit building windows.
- Shadows: stronger SSAO (radius 0.85, intensity 1.55, 10/14/20 samples by tier) that also darkens direct light softly, plus base contact AO and stronger contact shadows.
- Pedestrians: close crowd shots with readable clothes, skin and grounded shadows.
- Snapshot catalog: 154 offscreen Metal pictures (1280x720) - 108 grid (12 districts x 9 times), 9 material close-ups, 8 debug views, 8 Low/High pairs, 5 collision shots, 8 close cameras - plus contact sheet and manifest in the zip.
- Changelog and release: CHANGELOG.md logs every v1.14.0 CI run and fix; Tools/check_changelog.py gates it. Version 1.14.0 build 26, 73 Swift files (12 App, 42 Core, 19 Renderer).

All earlier milestones remain through M24.

Self-test: M1 to M24 checks including the M13.1 layout source-order check, M24 visual fidelity/snapshot/changelog checks and the 73 Swift file map.

Not checked without a real iPhone: on-device material look, fog, clouds, facades, palms, car paint, night bloom, SSAO and contact shadows, frame pacing and thermal behaviour.

Install with Sideloadly or AltStore using your own Apple ID. The app is unsigned and must be re-signed every 7 days with a free Apple ID.
