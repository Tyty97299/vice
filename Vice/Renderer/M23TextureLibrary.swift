import Foundation
import Metal
import MetalKit

/// M23 runtime PBR textures. Albedo maps load as sRGB; normal and ORM maps
/// load as linear. Cooked ASTC files win; the generated source PNG is the
/// fallback. ORM packing is AO in R, roughness in G, metallic in B.
struct M23TextureSet {
    let worldAlbedo: MTLTexture
    let worldNormal: MTLTexture
    let worldORM: MTLTexture
    let roadORM: MTLTexture
    let sidewalkORM: MTLTexture
    let carPaintORM: MTLTexture
    let propsNormal: MTLTexture
    let propsORM: MTLTexture
    let characterAlbedo: MTLTexture
    let characterNormal: MTLTexture
    let characterORM: MTLTexture
    let atlasORM: MTLTexture
}

final class M23TextureLibrary {
    private let device: MTLDevice
    private let loader: MTKTextureLoader
    private let bundle: Bundle
    private var cache: [String: MTLTexture] = [:]
    private let fallbackAlbedo: MTLTexture
    private let fallbackNormal: MTLTexture
    private let fallbackORM: MTLTexture

    init(device: MTLDevice, bundle: Bundle = .main) {
        self.device = device
        self.loader = MTKTextureLoader(device: device)
        self.bundle = bundle
        self.fallbackAlbedo = M23TextureLibrary.makeFallbackTexture(
            device: device, rgba: (255, 255, 255, 255), label: "M23 Fallback Albedo"
        )
        self.fallbackNormal = M23TextureLibrary.makeFallbackTexture(
            device: device, rgba: (128, 128, 255, 255), label: "M23 Fallback Normal"
        )
        self.fallbackORM = M23TextureLibrary.makeFallbackTexture(
            device: device, rgba: (255, 128, 0, 255), label: "M23 Fallback ORM"
        )
    }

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
            fatalError("M23 fallback texture allocation failed")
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

    private func fallback(for kind: M23AssetKind) -> MTLTexture {
        switch kind {
        case .worldNormal, .propsNormal, .characterNormal:
            return fallbackNormal
        case .worldORM, .roadORM, .sidewalkORM, .carPaintORM, .propsORM, .characterORM, .atlasORM:
            return fallbackORM
        case .worldAlbedo, .characterAlbedo:
            return fallbackAlbedo
        }
    }

    func texture(
        named name: String,
        kind: M23AssetKind,
        quality: GraphicsQuality,
        assetFolder: String = "M23Assets"
    ) -> MTLTexture {
        let key = "\(assetFolder)/\(name)-\(quality.rawValue)"
        if let cached = cache[key] { return cached }
        let srgb = M23TextureRules.isSRGB(kind)
        let wantsMips = M23TextureRules.usesMipmaps(kind)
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
                options: M23TextureLibrary.options(srgb: srgb, generateMipmaps: false)
            )
            if let texture = loaded, wantsMips, texture.mipmapLevelCount <= 1 {
                loaded = try? loader.newTexture(
                    URL: cookedURL,
                    options: M23TextureLibrary.options(srgb: srgb, generateMipmaps: true)
                )
            }
        }
        if loaded == nil, let sourceURL = bundle.url(
            forResource: name, withExtension: "png", subdirectory: sourceFolder
        ) {
            loaded = try? loader.newTexture(
                URL: sourceURL,
                options: M23TextureLibrary.options(srgb: srgb, generateMipmaps: wantsMips)
            )
        }
        let result = loaded ?? fallback(for: kind)
        cache[key] = result
        return result
    }

    func loadSet(quality: GraphicsQuality) -> M23TextureSet {
        M23TextureSet(
            worldAlbedo: texture(
                named: M23AssetCatalog.worldAtlasName(for: quality),
                kind: .worldAlbedo, quality: quality
            ),
            worldNormal: texture(
                named: M23AssetCatalog.worldNormalAssetName(for: quality),
                kind: .worldNormal, quality: quality
            ),
            worldORM: texture(
                named: M23AssetCatalog.worldORMAssetName(for: quality),
                kind: .worldORM, quality: quality
            ),
            roadORM: texture(
                named: M23AssetCatalog.roadORMAssetName(for: quality),
                kind: .roadORM, quality: quality
            ),
            sidewalkORM: texture(
                named: M23AssetCatalog.sidewalkORMAssetName(for: quality),
                kind: .sidewalkORM, quality: quality
            ),
            carPaintORM: texture(
                named: M23AssetCatalog.carPaintORMName,
                kind: .carPaintORM, quality: quality
            ),
            propsNormal: texture(
                named: M23AssetCatalog.propsNormalAssetName(for: quality),
                kind: .propsNormal, quality: quality
            ),
            propsORM: texture(
                named: M23AssetCatalog.propsORMAssetName(for: quality),
                kind: .propsORM, quality: quality
            ),
            characterAlbedo: texture(
                named: M23AssetCatalog.characterAlbedoName,
                kind: .characterAlbedo, quality: quality
            ),
            characterNormal: texture(
                named: M23AssetCatalog.characterNormalName,
                kind: .characterNormal, quality: quality
            ),
            characterORM: texture(
                named: M23AssetCatalog.characterORMName,
                kind: .characterORM, quality: quality
            ),
            atlasORM: texture(
                named: M23AssetCatalog.atlasORMAssetName(for: quality),
                kind: .atlasORM, quality: quality
            )
        )
    }

    func dropCache() {
        cache.removeAll(keepingCapacity: false)
    }
}
