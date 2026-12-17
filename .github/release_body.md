Unsigned Vice 1.16.0 (build 28), built by GitHub Actions on a macOS runner on top of v1.15.0.

M26 update:
- Realism pass: all fixes live in the shared shaders, renderer, character builder, city meshes and M26 assets the iPhone app uses; the snapshot harness renders through the same passes.
- Faces and characters: a new 4x2 face atlas (High 1024x512, Low 512x256) adds white sclera, dark iris and pupil, upper lid line, brows, shaded nose bridge with nostrils, defined lips and warm cheek/jaw shading. The shared character builder adds brow ridge, cheekbones, nose and lip geometry, inner ears, layered hair with a hairline, sideburns and quiff, hands with a finger block and thumb, tapered forearms, detailed shoes, waist shaping and clothing collar, pocket and seam detail; male shoulders are wider and skin tones are warmer.
- Sky and night lighting: soft warm sun halo, horizon haze, stronger stars and a warm night city glow; stronger cool blue night ambient; warmer, stronger streetlight pools; emissive caps keep storefronts, shop signs, lit windows, sign atlas and lamps/headlights below white clip.
- Ground and water: warm grey sidewalks about 20-25% darker with stains, repair patches and deeper expansion joints; darker, less blue night roads; sand dune undulation, footprints, ripples and a dark wet shoreline band; shallow turquoise water near shore, an animated white foam edge, wave normal detail and golden-hour sun glitter.
- Cars, palms and city: upright squared car fronts, body-colour grille surrounds with slats, hood creases, flush clear headlight lenses over dark housings with projectors, larger wheel wells, black rubber tyres with sidewall rings and machined five-spoke alloys; palms with nine ringed trunk segments, eighteen arching fronds, dense leaflets, five coconuts and a dead brown skirt; facades with varied stucco/concrete/stone walls, recessed window reveals, mullions, balconies with railings, grime streaks, parapet caps, roofline variation and a distant skyline backdrop; trimmed and dimmed storefront signs and doorways; ribbed weathered bins; matte cast-iron hydrants with bolts and paint wear.
- Snapshot catalog: 167 offscreen Metal pictures (1280x720) - all 161 M25 shots with unchanged cameras, times and groups under m26_ ids, plus 6 new close-ups (character full body 2.5 m, car side 4 m, palm crown 3 m, night shopfront with interior, shoreline water edge, downtown facade 5 m) - plus contact sheet and manifest in the zip.
- Changelog and release: CHANGELOG.md logs every v1.16.0 CI run and fix; Tools/check_changelog.py gates it. Version 1.16.0 build 28, 75 Swift files (12 App, 44 Core, 19 Renderer).

All earlier milestones remain through M26.

Self-test: M1 to M26 checks including the M13.1 layout source-order check, M26 realism/shared fixes/167-shot catalog/changelog checks and the 75 Swift file map.

Not checked without a real iPhone: on-device material look, faces, hair, hands, cars, palms, facades, night lighting, water and frame pacing.

Install with Sideloadly or AltStore using your own Apple ID. The app is unsigned and must be re-signed every 7 days with a free Apple ID.
