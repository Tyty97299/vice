import Foundation
import Metal
import MetalKit

/// M21 runtime textures. Every world texture is loaded through MTKTextureLoader
/// with explicit sRGB handling, generated mipmaps and private GPU storage.
/// Cooked ASTC PVR files are preferred; the committed source PNG is the
/// fallback when a cooked file is absent.
struct M21TextureSet {
    let worldAtlas: MTLTexture
    let atlasNormalRough: MTLTexture
    let atlasEmissive: MTLTexture
    let roadAlbedo: MTLTexture
    let roadNormalRough: MTLTexture
    let sidewalkAlbedo: MTLTexture
    let sidewalkNormalRough: MTLTexture
    let carPaintNormalRough: MTLTexture
}

final class M21TextureLibrary {
    private let device: MTLDevice
    private let loader: MTKTextureLoader
    private let bundle: Bundle
    private var cache: [String: MTLTexture] = [:]
    private let fallbackAlbedo: MTLTexture
    private let fallbackNormalRough: MTLTexture
    private let fallbackEmissive: MTLTexture

    init(device: MTLDevice, bundle: Bundle = .main) {
        self.device = device
        self.loader = MTKTextureLoader(device: device)
        self.bundle = bundle
        self.fallbackAlbedo = M21TextureLibrary.makeFallbackTexture(
            device: device, rgba: (255, 255, 255, 255), label: "M21 Fallback Albedo"
        )
        self.fallbackNormalRough = M21TextureLibrary.makeFallbackTexture(
            device: device, rgba: (128, 128, 255, 128), label: "M21 Fallback Normal Rough"
        )
        self.fallbackEmissive = M21TextureLibrary.makeFallbackTexture(
            device: device, rgba: (0, 0, 0, 255), label: "M21 Fallback Emissive"
        )
    }

    /// Loader options shared by cooked and source textures. Colour and emissive
    /// maps use sRGB; normal/roughness maps stay linear. Mipmaps are generated
    /// for PNG sources, and private storage keeps the GPU copy off the CPU.
    static func options(srgb: Bool, generateMipmaps: Bool) -> [MTKTextureLoader.Option: Any] {
        [
            .SRGB: NSNumber(value: srgb),
            .generateMipmaps: NSNumber(value: generateMipmaps),
            .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue),
            .textureStorageMode: NSNumber(value: MTLStorageMode.private.rawValue),
            .origin: MTKTextureLoader.Origin.topLeft.rawValue as NSString
        ]
    }

    private static func makeFallbackTexture(
        device: MTLDevice, rgba: (UInt8, UInt8, UInt8, UInt8), label: String
    ) -> MTLTexture {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba8Unorm, width: 1, height: 1, mipmapped: false
        )
        descriptor.usage = [.shaderRead]
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor) else {
            fatalError("M21 fallback texture allocation failed")
        }
        var pixel = [rgba.0, rgba.1, rgba.2, rgba.3]
        texture.replace(
            region: MTLRegionMake2D(0, 0, 1, 1),
            mipmapLevel: 0,
            withBytes: &pixel,
            bytesPerRow: 4
        )
        texture.label = label
        return texture
    }

    private func fallback(for kind: M21AssetKind) -> MTLTexture {
        switch kind {
        case .atlasNormalRough, .roadNormalRough, .sidewalkNormalRough, .carPaintNormalRough:
            return fallbackNormalRough
        case .atlasEmissive:
            return fallbackEmissive
        default:
            return fallbackAlbedo
        }
    }

    /// Loads one texture by asset name. Cooked ASTC PVR wins; the source PNG
    /// is the fallback. A neutral 1x1 texture keeps the shader safe if both
    /// files are missing.
    func texture(
        named name: String,
        kind: M21AssetKind,
        quality: GraphicsQuality,
        assetFolder: String = "M21Assets"
    ) -> MTLTexture {
        let key = "\(assetFolder)/\(name)-\(quality.rawValue)"
        if let cached = cache[key] { return cached }
        let srgb = M21TextureRules.isSRGB(kind)
        let wantsMips = M21TextureRules.usesMipmaps(kind)
        let cookedFolder = "\(assetFolder)/cooked"
        let sourceFolder = "\(assetFolder)/source"
        var loaded: MTLTexture?

        if let cookedURL = bundle.url(
            forResource: name, withExtension: "ktx", subdirectory: cookedFolder
        ) ?? bundle.url(
            forResource: name, withExtension: "pvr", subdirectory: cookedFolder
        ) {
            loaded = try? loader.newTexture(
                URL: cookedURL,
                options: M21TextureLibrary.options(srgb: srgb, generateMipmaps: false)
            )
            if let texture = loaded, wantsMips, texture.mipmapLevelCount <= 1 {
                loaded = try? loader.newTexture(
                    URL: cookedURL,
                    options: M21TextureLibrary.options(srgb: srgb, generateMipmaps: true)
                )
            }
        }
        if loaded == nil, let sourceURL = bundle.url(
            forResource: name, withExtension: "png", subdirectory: sourceFolder
        ) {
            loaded = try? loader.newTexture(
                URL: sourceURL,
                options: M21TextureLibrary.options(srgb: srgb, generateMipmaps: wantsMips)
            )
        }
        let result = loaded ?? fallback(for: kind)
        cache[key] = result
        return result
    }

    func loadSet(quality: GraphicsQuality) -> M21TextureSet {
        M21TextureSet(
            worldAtlas: texture(
                named: M21AssetCatalog.atlasAssetName(for: quality),
                kind: .worldAtlas, quality: quality
            ),
            atlasNormalRough: texture(
                named: M21AssetCatalog.normalRoughAssetName(for: quality),
                kind: .atlasNormalRough, quality: quality
            ),
            atlasEmissive: texture(
                named: M21AssetCatalog.emissiveAssetName(for: quality),
                kind: .atlasEmissive, quality: quality
            ),
            roadAlbedo: texture(
                named: M21AssetCatalog.roadAlbedoAssetName(for: quality),
                kind: .roadAlbedo, quality: quality
            ),
            roadNormalRough: texture(
                named: M21AssetCatalog.roadNormalRoughAssetName(for: quality),
                kind: .roadNormalRough, quality: quality
            ),
            sidewalkAlbedo: texture(
                named: M21AssetCatalog.sidewalkAlbedoAssetName(for: quality),
                kind: .sidewalkAlbedo, quality: quality
            ),
            sidewalkNormalRough: texture(
                named: M21AssetCatalog.sidewalkNormalRoughAssetName(for: quality),
                kind: .sidewalkNormalRough, quality: quality
            ),
            carPaintNormalRough: texture(
                named: M21AssetCatalog.carPaintNormalRoughName,
                kind: .carPaintNormalRough, quality: quality
            )
        )
    }

    func dropCache() {
        cache.removeAll(keepingCapacity: false)
    }
}
