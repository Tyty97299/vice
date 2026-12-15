import Foundation
import Metal

/// Hardware facts read from the current Metal device at launch.
/// These values are real device answers, not estimates.
struct DeviceCapabilities {
    enum QualityTier: String {
        case hardwareRayTracing = "hardware-ray-tracing"
        case rasterFallback = "raster-fallback"
    }

    let deviceName: String
    let supportsApple9: Bool
    let supportsRayTracing: Bool
    let recommendedWorkingSetMB: Double
    let qualityTier: QualityTier
    let summary: String

    init(device: MTLDevice) {
        let name = device.name
        let apple9 = device.supportsFamily(.apple9)
        // iOS 18 is the deployment floor, so the Metal 3 ray-tracing query
        // is always available.
        let rayTracing = device.supportsRaytracing
        let workingSetMB = Double(device.recommendedMaxWorkingSetSize) / (1024.0 * 1024.0)
        let tier: QualityTier = (apple9 && rayTracing) ? .hardwareRayTracing : .rasterFallback

        self.deviceName = name
        self.supportsApple9 = apple9
        self.supportsRayTracing = rayTracing
        self.recommendedWorkingSetMB = workingSetMB
        self.qualityTier = tier

        let workingSetText = String(format: "%.0f", workingSetMB)
        self.summary = "GPU=\(name) Apple9=\(apple9) HWRT=\(rayTracing) "
            + "recommendedWorkingSetMB=\(workingSetText) tier=\(tier.rawValue)"
    }
}
