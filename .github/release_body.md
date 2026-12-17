Unsigned Vice 1.19.0 (build 31), built by GitHub Actions on a macOS runner.

M29 gameplay and HUD pass:
- Wanted and police: crimes raise stars at once up to six, HUD stars refresh live with the real value, and police units spawn and chase.
- HUD redesign: 39 new @3x PNG icons and buttons in Vice/M29Assets; wanted and weapon top-left, small pause button top-center, cash and minimap top-right, compact health and armor bottom-left, speed, damage and five-zone car diagram bottom-right. The old bottom-center PHONE/GRAPHICS buttons, center health panel and top car banners are removed.
- Pause and menus: pause button opens Resume, Settings (graphics quality, audio, controls) and Main Menu; Main Menu has Continue and Settings.
- Punch: buffered input, punch animation, hits on people and cars, hit marker, impact effect, sound and wanted increase.
- Car damage: front, rear, left, right and roof zones drive both the HUD diagram and visible dents, glass, lamps, bumpers and roof crush.
- Cars: rebuilt sedan, coupe and SUV meshes with ten-spoke wheels, brake calipers, tread blocks, reflective glass, grille mesh, fog lamps, rear diffuser and shark-fin antenna.
- Snapshot catalog: 204 offscreen Metal pictures (1280x720) - the first 174 M28 shots under m29_ ids, 18 HUD/menu states and 12 car, damage, punch and police close-ups - plus contact sheet and manifest in the zip.
- Changelog and release: CHANGELOG.md logs every v1.19.0 CI run and fix; Tools/check_changelog.py gates it. Version 1.19.0 build 31, 80 Swift files (13 App, 48 Core, 19 Renderer).

All earlier milestones remain through M28.

Self-test: M1 to M29 checks including wanted, punch, five-zone damage, pause menu, HUD layout, 204-shot catalog, M29 assets and changelog checks.
