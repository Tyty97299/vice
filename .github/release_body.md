Unsigned Vice 1.17.0 (build 29), built by GitHub Actions on a macOS runner on top of v1.16.0.

M27 update:
- Realism pass: all fixes live in the shared shaders, renderer, character builder, city meshes and M27 assets the iPhone app uses; the snapshot harness renders through the same passes.
- Characters: natural proportions, tapered torso, sloped shoulders, fitted sleeves, fingers and thumb, layered hair with hairline, neutral face geometry, relaxed idle stance, M27 natural face atlas (High 2048x1024, Low 1024x512) with almond eyes, iris, catchlights, soft brows and thin skin-tone lips, 2x2 cloth atlas (High 1024x1024, Low 512x512), real skinned idle pedestrians.
- Cars: rebuilt sedan, coupe and pickup/SUV with straighter bodies, flat roofs, upright pillars, rubber trim, chrome beltline, dark flush wheel-well liners, no wedge and no wheel flares on shot 162 or any car; 0.66-0.68 m wheels with rubber tyres and five-spoke alloys.
- Palms: bent rachises, 14 arching plus 6 upright fronds, 34 narrow curved leaflets per side, drooping tips, varied greens, six coconuts and a dead brown skirt.
- Night lighting: flag-25 pools draw in a separate additive pass with smooth pow(1 - r, 2.8) falloff to zero, warm tint and soft core; no dark quads or hard ellipses; slight ambient and character fill lift.
- Storefronts: Tide Mart has a real 3D interior (floor, lit walls, ceiling panels, shelves with goods, gondola, drinks fridge, checkout counter, promo bin, interior OPEN sign) behind window frames, with a glass door swung inward; hydrant and ribbed bin kept.
- Facades and skyline: recessed window reveals, double mullions, sills, grime drips, floor bands and rain streaks; 14 varied skyline towers with setbacks, stepped crowns, spires, twin fins, beacons, four window grids and distance haze.
- Ground and water: wavy waterline, eased foam bands, calmer water normals, smooth band-free sand with a wet-sand band, warm grey concrete sidewalk and promenade.
- Snapshot catalog: 172 offscreen Metal pictures (1280x720) - the first 167 M26 shots unchanged under m27_ ids, 3 new close-ups (natural crowd 3 m, Tide Mart interior 2 m, night sidewalk pool check) and a separate daytime downtown Low/High pair - plus contact sheet and manifest in the zip.
- Changelog and release: CHANGELOG.md logs every v1.17.0 CI run and fix; Tools/check_changelog.py gates it. Version 1.17.0 build 29, 76 Swift files (12 App, 45 Core, 19 Renderer).

All earlier milestones remain through M27.

Self-test: M1 to M27 checks including the M13.1 layout source-order check, M27 realism/shared fixes/172-shot catalog/changelog checks and the 76 Swift file map.
