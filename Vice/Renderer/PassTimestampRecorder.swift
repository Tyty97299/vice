import Foundation
import Metal

/// Indices into the timestamp counter sample buffer for one frame.
enum PassStamp {
    static let shadowStart = 0
    static let shadowEnd = 1
    static let sceneStart = 2
    static let sceneEnd = 3
    static let ssaoStart = 4
    static let ssaoEnd = 5
    static let blurStart = 6
    static let blurEnd = 7
    static let bloomStart = 8
    static let bloomEnd = 9
    static let exposureStart = 10
    static let exposureEnd = 11
    static let toneStart = 12
    static let toneEnd = 13
    static let reflectionStart = 14
    static let reflectionEnd = 15
    static let sampleCount = 16
}

/// Owns a small ring of timestamp counter sample buffers. Each in-flight frame
/// that uses GPU pass timestamps holds one slot until its command buffer
/// completes. If the device does not support timestamp counters, the recorder
/// stays unavailable and the renderer falls back to CPU encode timings.
final class PassTimestampRecorder {
    private struct Slot {
        let buffer: MTLCounterSampleBuffer
        var inUse: Bool
    }

    private var slots: [Slot] = []
    let isAvailable: Bool

    init(device: MTLDevice, slotCount: Int = 4) {
        guard let counterSets = device.counterSets,
              let timestampSet = counterSets.first(where: { $0.name == MTLCommonCounterSet.timestamp.rawValue }),
              timestampSet.counters.contains(where: { $0.name == MTLCommonCounter.timestamp.rawValue }) else {
            self.isAvailable = false
            return
        }

        let descriptor = MTLCounterSampleBufferDescriptor()
        descriptor.counterSet = timestampSet
        descriptor.sampleCount = PassStamp.sampleCount
        descriptor.storageMode = .shared
        descriptor.label = "Vice Frame Pass Timestamps"

        var created: [Slot] = []
        let wantedSlots = max(1, min(slotCount, 8))
        for _ in 0..<wantedSlots {
            guard let buffer = try? device.makeCounterSampleBuffer(descriptor: descriptor) else {
                created.removeAll()
                break
            }
            created.append(Slot(buffer: buffer, inUse: false))
        }
        self.slots = created
        self.isAvailable = !created.isEmpty
    }

    /// Returns a free timestamp slot for the current frame, or nil if all slots
    /// are still in use or GPU pass timestamps are not supported.
    func acquire() -> (index: Int, buffer: MTLCounterSampleBuffer)? {
        for index in slots.indices where !slots[index].inUse {
            slots[index].inUse = true
            return (index, slots[index].buffer)
        }
        return nil
    }

    func release(_ index: Int) {
        guard slots.indices.contains(index) else { return }
        slots[index].inUse = false
    }

    /// Resolves all timestamp samples in the buffer into nanosecond timestamps.
    static func resolveTimestamps(_ buffer: MTLCounterSampleBuffer) -> [UInt64]? {
        guard let data = try? buffer.resolveCounterRange(0..<PassStamp.sampleCount) else {
            return nil
        }
        let stride = MemoryLayout<UInt64>.stride
        guard data.count >= PassStamp.sampleCount * stride else {
            return nil
        }
        var values = [UInt64](repeating: 0, count: PassStamp.sampleCount)
        data.withUnsafeBytes { raw in
            for index in 0..<PassStamp.sampleCount {
                values[index] = raw.loadUnaligned(fromByteOffset: index * stride, as: UInt64.self)
            }
        }
        return values
    }

    /// Converts two resolved GPU timestamps into milliseconds. Resolved Apple
    /// GPU timestamps are nanoseconds (`MTLTimestamp`).
    static func milliseconds(_ stamps: [UInt64], from start: Int, to end: Int) -> Double? {
        guard stamps.indices.contains(start), stamps.indices.contains(end) else {
            return nil
        }
        let first = stamps[start]
        let second = stamps[end]
        guard first != MTLCounterErrorValue, second != MTLCounterErrorValue, second > first else {
            return nil
        }
        return Double(second - first) / 1_000_000.0
    }
}
