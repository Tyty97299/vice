#!/usr/bin/env python3
"""One-shot apply script for the M23 run 49971137942 snapshot readback fix."""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

PROP_OLD = r'''    let outputTexture: MTLTexture
    let dummyShadow: MTLTexture'''
PROP_NEW = r'''    let outputTexture: MTLTexture
    let readbackBuffer: MTLBuffer
    let dummyShadow: MTLTexture'''

OUT_OLD = r'''        self.outputTexture = try makeTarget(.rgba8Unorm_srgb, width, height, usage: [.renderTarget, .shaderRead], storage: .shared, label: "Snapshot Output")'''
OUT_NEW = r'''        self.outputTexture = try makeTarget(.rgba8Unorm_srgb, width, height, usage: [.renderTarget, .shaderRead], storage: .private, label: "Snapshot Output")
        guard let readback = device.makeBuffer(length: width * height * 4, options: .storageModeShared) else {
            throw RendererError.targetAllocationFailed("readback buffer")
        }
        self.readbackBuffer = readback'''

TONE_OLD = r'''        tone.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        tone.endEncoding()

        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        if let error = commandBuffer.error {
            throw RendererError.pipelineFailed("command buffer: \(error.localizedDescription)")
        }

        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        outputTexture.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        return bytes'''

TONE_NEW = r'''        tone.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        tone.endEncoding()

        // Copy the private tone-map target into a shared buffer for CPU readback.
        guard let blit = commandBuffer.makeBlitCommandEncoder() else {
            throw RendererError.targetAllocationFailed("readback blit encoder")
        }
        blit.label = "M23 Readback"
        blit.copy(
            from: outputTexture, sourceSlice: 0, sourceLevel: 0,
            sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: width, height: height, depth: 1),
            to: readbackBuffer, destinationOffset: 0,
            destinationBytesPerRow: width * 4,
            destinationBytesPerImage: width * height * 4
        )
        blit.endEncoding()

        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        if let error = commandBuffer.error {
            throw RendererError.pipelineFailed("command buffer: \(error.localizedDescription)")
        }

        let length = width * height * 4
        let pointer = readbackBuffer.contents().bindMemory(to: UInt8.self, capacity: length)
        return Array(UnsafeBufferPointer(start: pointer, count: length))'''

STATS_OLD = r'''func main() {
    var metallibPath = "/tmp/Shaders.metallib"'''
STATS_NEW = r'''struct PictureStats {
    let pixels: Int
    let alphaNonZero: Int
    let rgbNonZero: Int
    let meanRGB: Double
    let meanAlpha: Double
}

func pictureStats(_ bytes: [UInt8]) -> PictureStats {
    let pixels = bytes.count / 4
    var alphaNonZero = 0
    var rgbNonZero = 0
    var sumRGB: UInt64 = 0
    var sumAlpha: UInt64 = 0
    bytes.withUnsafeBufferPointer { buf in
        guard let base = buf.baseAddress else { return }
        for i in 0..<pixels {
            let r = Int(base[i * 4])
            let g = Int(base[i * 4 + 1])
            let b = Int(base[i * 4 + 2])
            let a = Int(base[i * 4 + 3])
            if a != 0 { alphaNonZero += 1 }
            if r + g + b > 0 { rgbNonZero += 1 }
            sumRGB += UInt64(r + g + b)
            sumAlpha += UInt64(a)
        }
    }
    return PictureStats(
        pixels: pixels,
        alphaNonZero: alphaNonZero,
        rgbNonZero: rgbNonZero,
        meanRGB: Double(sumRGB) / Double(max(1, pixels * 3)),
        meanAlpha: Double(sumAlpha) / Double(max(1, pixels))
    )
}

func main() {
    var metallibPath = "/tmp/Shaders.metallib"'''

LOOP_OLD = r'''        for (index, shot) in shots.enumerated() {
            let bytes = try renderer.render(shot: shot, elapsed: Float(index) * 0.37)
            let url = outURL.appendingPathComponent(shot.id + ".png")'''
LOOP_NEW = r'''        for (index, shot) in shots.enumerated() {
            let bytes = try renderer.render(shot: shot, elapsed: Float(index) * 0.37)
            let stats = pictureStats(bytes)
            let blankThreshold = stats.pixels / 100
            if stats.alphaNonZero < stats.pixels / 2 || stats.rgbNonZero < blankThreshold || stats.meanRGB < 0.5 {
                print("M23Snapshots: blank or near-black picture \(shot.id): alpha>0 \(stats.alphaNonZero)/\(stats.pixels), rgb>0 \(stats.rgbNonZero)/\(stats.pixels), meanRGB \(stats.meanRGB), meanAlpha \(stats.meanAlpha)")
                exit(1)
            }
            if probe {
                print("M23Snapshots: probe stats alpha>0 \(stats.alphaNonZero)/\(stats.pixels), rgb>0 \(stats.rgbNonZero)/\(stats.pixels), meanRGB \(stats.meanRGB), meanAlpha \(stats.meanAlpha)")
            }
            let url = outURL.appendingPathComponent(shot.id + ".png")'''

CHANGELOG_OLD = r'''## [1.12.0] - 2026-12-16'''

CHANGELOG_NEW = r'''- 2026-12-17 — Run `49971137942` (commit `f33ced4`, run #108): every job
  passed. `snapshots-probe` rendered the probe shot, the 108 pictures, the
  contact sheet and the zip; the arm64 fallback was skipped. `build` passed the
  3696-check self-test, built the generic iOS app, packaged
  `Vice_v1.13.0.ipa` (65,096,214 bytes; Info.plist 1.13.0 build 25, bundle
  `com.tyty97299.vice`, 21 cooked M23 KTX maps, no code signature) and the
  release job attached both assets to `v1.13.0`. Checking the screenshots zip
  showed all 108 PNGs were identical RGBA (0,0,0,0): the harness read the tone
  map target with `getBytes` from a shared sRGB texture and got zeros on the
  Apple Paravirtual device. Fix: `Tools/M23Snapshots/main.swift` renders into a
  private texture, blits it into a shared `MTLBuffer`, reads the buffer, and
  now fails the probe or render step if any picture is blank or near-black.
  The blank screenshots zip must be replaced by a following green run.

## [1.12.0] - 2026-12-16'''

REPLACEMENTS = [
    ("Tools/M23Snapshots/main.swift", [
        (PROP_OLD, PROP_NEW),
        (OUT_OLD, OUT_NEW),
        (TONE_OLD, TONE_NEW),
        (STATS_OLD, STATS_NEW),
        (LOOP_OLD, LOOP_NEW),
    ]),
    ("CHANGELOG.md", [(CHANGELOG_OLD, CHANGELOG_NEW)]),
]


def main():
    problems = []
    applied = 0
    skipped = 0
    for rel, pairs in REPLACEMENTS:
        path = os.path.join(ROOT, rel)
        if not os.path.exists(path):
            problems.append("missing file " + rel)
            continue
        with open(path, "r", encoding="utf-8") as f:
            text = f.read()
        original = text
        for index, (old, new) in enumerate(pairs):
            if new in text:
                skipped += 1
                print("already applied %s #%d" % (rel, index + 1))
            elif old in text:
                text = text.replace(old, new, 1)
                applied += 1
                print("applied %s #%d" % (rel, index + 1))
            else:
                problems.append("%s #%d: old or new snippet not found" % (rel, index + 1))
        if text != original:
            with open(path, "w", encoding="utf-8", newline="") as f:
                f.write(text)
    if problems:
        for problem in problems:
            print("ERROR: " + problem)
        sys.exit(1)
    print("M23 fixes 3 applied: %d replacements, %d already present" % (applied, skipped))


if __name__ == "__main__":
    main()
