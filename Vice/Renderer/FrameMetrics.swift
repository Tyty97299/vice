import Foundation

struct FrameSample {
    let fps: Double
    let averageMs: Double
    let worstMs: Double
    let frameCount: Int
}

/// Measures the interval between presented frames and reports one sample per
/// window. It is driven from the Metal view callback on the main thread.
final class FrameMetrics {
    private let reportInterval: CFTimeInterval
    private var lastTimestamp: CFTimeInterval = 0
    private var windowStart: CFTimeInterval = 0
    private var intervalSum: Double = 0
    private var intervalCount: Int = 0
    private var worstInterval: Double = 0

    init(reportInterval: CFTimeInterval = 1.0) {
        self.reportInterval = reportInterval
    }

    func record(at timestamp: CFTimeInterval) -> FrameSample? {
        guard timestamp > 0 else { return nil }

        guard lastTimestamp > 0 else {
            lastTimestamp = timestamp
            windowStart = timestamp
            return nil
        }

        let delta = timestamp - lastTimestamp
        lastTimestamp = timestamp

        // A long gap means the app was paused, backgrounded, or hitched
        // badly. Start a fresh window instead of mixing it into the average.
        if delta <= 0 || delta > 0.5 {
            resetWindow(at: timestamp)
            return nil
        }

        intervalSum += delta
        intervalCount += 1
        if delta > worstInterval {
            worstInterval = delta
        }

        let elapsed = timestamp - windowStart
        guard elapsed >= reportInterval, intervalCount > 0 else { return nil }

        let sample = FrameSample(
            fps: Double(intervalCount) / elapsed,
            averageMs: (intervalSum / Double(intervalCount)) * 1000.0,
            worstMs: worstInterval * 1000.0,
            frameCount: intervalCount
        )
        resetWindow(at: timestamp)
        return sample
    }

    private func resetWindow(at timestamp: CFTimeInterval) {
        windowStart = timestamp
        intervalSum = 0
        intervalCount = 0
        worstInterval = 0
    }
}
