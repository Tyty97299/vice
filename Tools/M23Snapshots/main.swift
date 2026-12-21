import AppKit
import Foundation
import Metal
import MetalKit
import simd

// History markers kept for the self-test: M26SnapshotCatalog.shots, M26Version.marketing,
// M26Version.build, M26MaterialRules.faceAtlasName(for:) in "Vice/M26Assets/source".
// M27 history marker: M27SnapshotCatalog, M27Version.marketing, M27Version.build, Render the 172.
// M30 offscreen snapshot harness. Renders the 204 unchanged M29 shots under
// their m29_ ids, 1 new M30 punch-target close-up and 15 M30 UI shots at real
// phone point sizes. (M29 history marker: M29SnapshotCatalog, M29Version.marketing,
// M29Version.build, M29SnapshotCatalog.shots, M30SnapshotCatalog, M30HUDDraw.renderUIShot).
// M30 history marker: M30Version.marketing, M30Version.build, M30SnapshotCatalog.shots.
// M31 vehicle craft harness: the 220 M30 shots keep their ids, cameras and
// scenarios; 7 M31 close-ups join under m31_220..m31_226 for 227 pictures.
// M31/M32 history marker: M32SnapshotCatalog.shots, M32SnapshotCatalog.uiShots,
// M32Version.marketing, M32Version.build (M33 now renders the live catalog).
// M31 uses M32SnapshotCatalog and M32Version while M30HUDDraw.renderUIShot
// keeps the 15 M30 UI shots unchanged.
// M33 uses M34SnapshotCatalog and M33Version: the 230 M32 shots keep their
// ids and cameras, 15 new M33 3D shots and 9 new M33 UI shots join for 254.
// M33 offscreen snapshots; M30HUDDraw.renderUIShot branches to M33HUDDraw.
// through the same passes the iPhone app runs: cascaded shadows, M23 sky
// environment capture, HDR scene with the real M21/M22/M23 textures, SSR or
// cubemap reflections with denoise, SSAO + blur, bloom chain, auto exposure
// and the ACES tone map. Keeps the M23SnapshotCatalog, M23TextureLibrary,
// M23EnvironmentCapture, meshFragment, toneMapFragment and M23Snapshots
// tokens for the M23 self-test.
// Run from the repo root:
//   /tmp/m23-snapshots --metallib /tmp/Shaders.metallib --out /tmp/m23-shots
// Add --probe to render only the first shot and exit. Add --only <text> to
// render matching shots, --quality low|high to override, --limit N to cap.

enum RendererError: LocalizedError {
    case functionMissing(String)
    case pipelineFailed(String)
    case targetAllocationFailed(String)

    var errorDescription: String? {
        switch self {
        case .functionMissing(let name): return "Missing shader function \(name)"
        case .pipelineFailed(let detail): return "Pipeline failed: \(detail)"
        case .targetAllocationFailed(let detail): return "Target allocation failed: \(detail)"
        }
    }
}

struct HarnessMesh {
    let vertexBuffer: MTLBuffer
    let indexBuffer: MTLBuffer
    let indexCount: Int
}

final class M23SnapshotRenderer {
    let device: MTLDevice
    let library: MTLLibrary
    let queue: MTLCommandQueue
    let width: Int
    let height: Int
    let root: URL
    let loader: MTKTextureLoader

    let sceneDirect: MTLTexture
    let sceneMask: MTLTexture
    let sceneIndirect: MTLTexture
    let depthTexture: MTLTexture
    let ssaoRaw: MTLTexture
    let ssaoBlur: MTLTexture
    let outputTexture: MTLTexture
    let aaTexture: MTLTexture
    let readbackBuffer: MTLBuffer
    let detailTexture: MTLTexture

    let shadowTextures: [MTLTexture]
    let reflectionHighRaw: MTLTexture
    let reflectionHighBlur: MTLTexture
    let reflectionLowRaw: MTLTexture
    let reflectionLowBlur: MTLTexture
    let m35ShadowTiles: [MTLTexture]
    let m35GIRaw: MTLTexture
    let m35GIBlur: MTLTexture
    let bloomDown: [MTLTexture]
    let bloomUp: [MTLTexture]
    let exposureA: MTLTexture
    let exposureB: MTLTexture
    let exposureSeedBuffer: MTLBuffer
    let telemetryBuffer: MTLBuffer

    let skyPipeline: MTLRenderPipelineState
    let meshPipeline: MTLRenderPipelineState
    let skinnedPipeline: MTLRenderPipelineState
    let toneMapPipeline: MTLRenderPipelineState
    let fxaaPipeline: MTLRenderPipelineState
    let cityShadowPipeline: MTLRenderPipelineState
    let skinnedShadowPipeline: MTLRenderPipelineState
    let rainPipeline: MTLRenderPipelineState
    let poolPipeline: MTLRenderPipelineState
    let glassPipeline: MTLRenderPipelineState
    let smokePipeline: MTLRenderPipelineState
    let ssaoPipeline: MTLComputePipelineState
    let ssaoBlurPipeline: MTLComputePipelineState
    let bloomDownsamplePipeline: MTLComputePipelineState
    let bloomUpsamplePipeline: MTLComputePipelineState
    let autoExposurePipeline: MTLComputePipelineState
    let reflectionSSRPipeline: MTLComputePipelineState
    let reflectionCubemapPipeline: MTLComputePipelineState
    let reflectionDenoisePipeline: MTLComputePipelineState
    let m35GIPipeline: MTLComputePipelineState
    let m35GIBlurPipeline: MTLComputePipelineState
    let skyDepthState: MTLDepthStencilState
    let meshDepthState: MTLDepthStencilState
    let shadowDepthState: MTLDepthStencilState
    let rainDepthState: MTLDepthStencilState
    let environment: M23EnvironmentCapture
    let m21High: M21TextureSet
    let m21Low: M21TextureSet
    let m23High: M23TextureSet
    let m23Low: M23TextureSet
    let m22High: MTLTexture
    let m22Low: MTLTexture
    let m25SignHigh: MTLTexture
    let m25SignLow: MTLTexture
    let m25FaceHigh: MTLTexture
    let m25FaceLow: MTLTexture
    let m27ClothHigh: MTLTexture
    let m27ClothLow: MTLTexture
    let prototypeMeshes: [HarnessMesh?]
    let skinnedMeshes: [HarnessMesh?]

    init(device: MTLDevice, library: MTLLibrary, root: URL, width: Int, height: Int) throws {
        self.device = device
        self.library = library
        self.root = root
        self.width = width
        self.height = height
        let textureLoader = MTKTextureLoader(device: device)
        self.loader = textureLoader
        guard let queue = device.makeCommandQueue() else {
            throw RendererError.targetAllocationFailed("command queue")
        }
        self.queue = queue

        func makeTarget(_ format: MTLPixelFormat, _ w: Int, _ h: Int, usage: MTLTextureUsage, storage: MTLStorageMode, label: String) throws -> MTLTexture {
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: w, height: h, mipmapped: false)
            desc.usage = usage
            desc.storageMode = storage
            guard let tex = device.makeTexture(descriptor: desc) else {
                throw RendererError.targetAllocationFailed(label)
            }
            tex.label = label
            return tex
        }

        self.sceneDirect = try makeTarget(.rgba16Float, width, height, usage: [.renderTarget, .shaderRead], storage: .private, label: "Scene Direct")
        self.sceneMask = try makeTarget(.r8Unorm, width, height, usage: [.renderTarget, .shaderRead], storage: .private, label: "Scene Mask")
        self.sceneIndirect = try makeTarget(.rgba16Float, width, height, usage: [.renderTarget, .shaderRead], storage: .private, label: "Scene Indirect")
        self.depthTexture = try makeTarget(.depth32Float, width, height, usage: [.renderTarget, .shaderRead], storage: .private, label: "Scene Depth")
        let halfW = max(1, width / 2)
        let halfH = max(1, height / 2)
        self.ssaoRaw = try makeTarget(.r8Unorm, halfW, halfH, usage: [.shaderRead, .shaderWrite], storage: .private, label: "SSAO Raw")
        self.ssaoBlur = try makeTarget(.r8Unorm, halfW, halfH, usage: [.shaderRead, .shaderWrite], storage: .private, label: "SSAO Blur")
        self.outputTexture = try makeTarget(.rgba8Unorm_srgb, width, height, usage: [.renderTarget, .shaderRead], storage: .private, label: "Snapshot Output")
        self.aaTexture = try makeTarget(.rgba8Unorm_srgb, width, height, usage: [.renderTarget, .shaderRead], storage: .private, label: "M37 FXAA Color")
        guard let readback = device.makeBuffer(length: width * height * 4, options: .storageModeShared) else {
            throw RendererError.targetAllocationFailed("readback buffer")
        }
        self.readbackBuffer = readback

        // Detail texture: same generator the app uses.
        let detailSize = M9DetailTexture.defaultSize
        let detailPixels = M9DetailTexture.generateRGBA(size: detailSize)
        let detailDesc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: detailSize, height: detailSize, mipmapped: false)
        detailDesc.usage = [.shaderRead]
        detailDesc.storageMode = .shared
        guard let detail = device.makeTexture(descriptor: detailDesc) else {
            throw RendererError.targetAllocationFailed("detail texture")
        }
        detailPixels.withUnsafeBytes { raw in
            if let base = raw.baseAddress {
                detail.replace(region: MTLRegionMake2D(0, 0, detailSize, detailSize), mipmapLevel: 0, withBytes: base, bytesPerRow: detailSize * 4)
            }
        }
        detail.label = "M9 Detail"
        self.detailTexture = detail

        // Shadow cascades: High [2048, 1536, 1024], Low [1024, 1024].
        var shadows: [MTLTexture] = []
        for (i, size) in [2048, 1536, 1024].enumerated() {
            shadows.append(try makeTarget(.depth32Float, size, size, usage: [.renderTarget, .shaderRead], storage: .private, label: "Shadow Cascade \(i)"))
        }
        self.shadowTextures = shadows

        // Reflection targets: High SSR half res, Low cubemap quarter res.
        let reflHighW = max(1, width / 2)
        let reflHighH = max(1, height / 2)
        let reflLowW = max(1, width / 4)
        let reflLowH = max(1, height / 4)
        self.reflectionHighRaw = try makeTarget(.rgba16Float, reflHighW, reflHighH, usage: [.shaderRead, .shaderWrite], storage: .private, label: "Reflection High Raw")
        self.reflectionHighBlur = try makeTarget(.rgba16Float, reflHighW, reflHighH, usage: [.shaderRead, .shaderWrite], storage: .private, label: "Reflection High Blur")
        self.reflectionLowRaw = try makeTarget(.rgba16Float, reflLowW, reflLowH, usage: [.shaderRead, .shaderWrite], storage: .private, label: "Reflection Low Raw")
        self.reflectionLowBlur = try makeTarget(.rgba16Float, reflLowW, reflLowH, usage: [.shaderRead, .shaderWrite], storage: .private, label: "Reflection Low Blur")
        // M35 Phase 2: four local light shadow tiles and half-res GI ping-pong.
        var m35Tiles: [MTLTexture] = []
        for tile in 0..<M35ShadowRules.maxLocalLights {
            m35Tiles.append(try makeTarget(.depth32Float, M35ShadowRules.tileSize, M35ShadowRules.tileSize, usage: [.renderTarget, .shaderRead], storage: .private, label: "M35 Local Shadow \(tile)"))
        }
        self.m35ShadowTiles = m35Tiles
        self.m35GIRaw = try makeTarget(.rgba16Float, halfW, halfH, usage: [.shaderRead, .shaderWrite], storage: .private, label: "M35 GI Raw")
        self.m35GIBlur = try makeTarget(.rgba16Float, halfW, halfH, usage: [.shaderRead, .shaderWrite], storage: .private, label: "M35 GI Blur")

        // Bloom chain: 6 down levels and 5 up levels from half resolution.
        var downs: [MTLTexture] = []
        var ups: [MTLTexture] = []
        var bw = max(1, width / 2)
        var bh = max(1, height / 2)
        for level in 0..<6 {
            downs.append(try makeTarget(.rgba16Float, bw, bh, usage: [.shaderRead, .shaderWrite], storage: .private, label: "Bloom Down \(level)"))
            if level > 0 {
                let prevW = max(1, downs[level - 1].width)
                let prevH = max(1, downs[level - 1].height)
                ups.append(try makeTarget(.rgba16Float, prevW, prevH, usage: [.shaderRead, .shaderWrite], storage: .private, label: "Bloom Up \(level - 1)"))
            }
            bw = max(1, bw / 2)
            bh = max(1, bh / 2)
        }
        self.bloomDown = downs
        self.bloomUp = ups

        // Auto exposure ping-pong textures (1x1 float, private) plus a shared
        // seed buffer and telemetry buffer.
        self.exposureA = try makeTarget(.rgba32Float, 1, 1, usage: [.shaderRead, .shaderWrite], storage: .private, label: "Exposure A")
        self.exposureB = try makeTarget(.rgba32Float, 1, 1, usage: [.shaderRead, .shaderWrite], storage: .private, label: "Exposure B")
        guard let seed = device.makeBuffer(length: 4, options: .storageModeShared),
              let telemetry = device.makeBuffer(length: 16, options: .storageModeShared) else {
            throw RendererError.targetAllocationFailed("exposure buffers")
        }
        self.exposureSeedBuffer = seed
        self.telemetryBuffer = telemetry

        func makeRenderPipeline(_ label: String, _ vertex: String, _ fragment: String, color: MTLPixelFormat, depth: MTLPixelFormat?, mask: MTLPixelFormat?, indirect: MTLPixelFormat?, additive: Bool = false, alphaBlend: Bool = false) throws -> MTLRenderPipelineState {
            guard let vf = library.makeFunction(name: vertex) else { throw RendererError.functionMissing(vertex) }
            guard let ff = library.makeFunction(name: fragment) else { throw RendererError.functionMissing(fragment) }
            let desc = MTLRenderPipelineDescriptor()
            desc.label = label
            desc.vertexFunction = vf
            desc.fragmentFunction = ff
            desc.colorAttachments[0].pixelFormat = color
            if let mask = mask { desc.colorAttachments[1].pixelFormat = mask }
            if let indirect = indirect { desc.colorAttachments[2].pixelFormat = indirect }
            if let depth = depth { desc.depthAttachmentPixelFormat = depth }
            if alphaBlend {
                // M34 glass and smoke: straight alpha blend; mask and indirect
                // attachments use zero/one blending so they stay untouched.
                desc.colorAttachments[0].isBlendingEnabled = true
                desc.colorAttachments[0].rgbBlendOperation = .add
                desc.colorAttachments[0].alphaBlendOperation = .add
                desc.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
                desc.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
                desc.colorAttachments[0].sourceAlphaBlendFactor = .zero
                desc.colorAttachments[0].destinationAlphaBlendFactor = .one
                if mask != nil {
                    desc.colorAttachments[1].isBlendingEnabled = true
                    desc.colorAttachments[1].rgbBlendOperation = .add
                    desc.colorAttachments[1].alphaBlendOperation = .add
                    desc.colorAttachments[1].sourceRGBBlendFactor = .zero
                    desc.colorAttachments[1].destinationRGBBlendFactor = .one
                    desc.colorAttachments[1].sourceAlphaBlendFactor = .zero
                    desc.colorAttachments[1].destinationAlphaBlendFactor = .one
                }
                if indirect != nil {
                    desc.colorAttachments[2].isBlendingEnabled = true
                    desc.colorAttachments[2].rgbBlendOperation = .add
                    desc.colorAttachments[2].alphaBlendOperation = .add
                    desc.colorAttachments[2].sourceRGBBlendFactor = .zero
                    desc.colorAttachments[2].destinationRGBBlendFactor = .one
                    desc.colorAttachments[2].sourceAlphaBlendFactor = .zero
                    desc.colorAttachments[2].destinationAlphaBlendFactor = .one
                }
            }
            if additive {
                desc.colorAttachments[0].isBlendingEnabled = true
                desc.colorAttachments[0].rgbBlendOperation = .add
                desc.colorAttachments[0].alphaBlendOperation = .add
                desc.colorAttachments[0].sourceRGBBlendFactor = .one
                desc.colorAttachments[0].destinationRGBBlendFactor = .one
                desc.colorAttachments[0].sourceAlphaBlendFactor = .zero
                desc.colorAttachments[0].destinationAlphaBlendFactor = .one
                if mask != nil {
                    desc.colorAttachments[1].isBlendingEnabled = true
                    desc.colorAttachments[1].rgbBlendOperation = .add
                    desc.colorAttachments[1].alphaBlendOperation = .add
                    desc.colorAttachments[1].sourceRGBBlendFactor = .zero
                    desc.colorAttachments[1].destinationRGBBlendFactor = .one
                    desc.colorAttachments[1].sourceAlphaBlendFactor = .zero
                    desc.colorAttachments[1].destinationAlphaBlendFactor = .one
                }
                if indirect != nil {
                    desc.colorAttachments[2].isBlendingEnabled = true
                    desc.colorAttachments[2].rgbBlendOperation = .add
                    desc.colorAttachments[2].alphaBlendOperation = .add
                    desc.colorAttachments[2].sourceRGBBlendFactor = .zero
                    desc.colorAttachments[2].destinationRGBBlendFactor = .one
                    desc.colorAttachments[2].sourceAlphaBlendFactor = .zero
                    desc.colorAttachments[2].destinationAlphaBlendFactor = .one
                }
            }
            do {
                return try device.makeRenderPipelineState(descriptor: desc)
            } catch {
                throw RendererError.pipelineFailed("\(label): \(error.localizedDescription)")
            }
        }

        func makeDepthOnlyPipeline(_ label: String, _ vertex: String) throws -> MTLRenderPipelineState {
            guard let vf = library.makeFunction(name: vertex) else { throw RendererError.functionMissing(vertex) }
            let desc = MTLRenderPipelineDescriptor()
            desc.label = label
            desc.vertexFunction = vf
            desc.fragmentFunction = nil
            desc.depthAttachmentPixelFormat = .depth32Float
            do {
                return try device.makeRenderPipelineState(descriptor: desc)
            } catch {
                throw RendererError.pipelineFailed("\(label): \(error.localizedDescription)")
            }
        }

        self.skyPipeline = try makeRenderPipeline("M24 Sky", "skyVertex", "skyFragment", color: .rgba16Float, depth: .depth32Float, mask: .r8Unorm, indirect: .rgba16Float)
        self.meshPipeline = try makeRenderPipeline("M24 Mesh", "cityVertex", "meshFragment", color: .rgba16Float, depth: .depth32Float, mask: .r8Unorm, indirect: .rgba16Float)
        self.skinnedPipeline = try makeRenderPipeline("M24 Skinned", "skinnedVertex", "meshFragment", color: .rgba16Float, depth: .depth32Float, mask: .r8Unorm, indirect: .rgba16Float)
        self.toneMapPipeline = try makeRenderPipeline("M24 Tone Map", "toneMapVertex", "toneMapFragment", color: .rgba8Unorm_srgb, depth: nil, mask: nil, indirect: nil)
        self.fxaaPipeline = try makeRenderPipeline("M37 FXAA", "fxaaVertex", "fxaaFragment", color: .rgba8Unorm_srgb, depth: nil, mask: nil, indirect: nil)
        self.cityShadowPipeline = try makeDepthOnlyPipeline("M24 City Shadow", "cityShadowVertex")
        self.skinnedShadowPipeline = try makeDepthOnlyPipeline("M24 Skinned Shadow", "skinnedShadowVertex")
        self.rainPipeline = try makeRenderPipeline("M24 Rain", "rainVertex", "rainFragment", color: .rgba16Float, depth: .depth32Float, mask: .r8Unorm, indirect: .rgba16Float, additive: true)
        // M27 additive lamp pool pass.
        self.poolPipeline = try makeRenderPipeline("M27 Additive Light Pools", "cityVertex", "meshFragment", color: .rgba16Float, depth: .depth32Float, mask: .r8Unorm, indirect: .rgba16Float, additive: true)
        // M34 blended glass pass and soft smoke billboard pass.
        self.glassPipeline = try makeRenderPipeline("M34 Glass", "cityVertex", "m34GlassFragment", color: .rgba16Float, depth: .depth32Float, mask: .r8Unorm, indirect: .rgba16Float, alphaBlend: true)
        self.smokePipeline = try makeRenderPipeline("M34 Soft Smoke", "m34SmokeVertex", "m34SmokeFragment", color: .rgba16Float, depth: .depth32Float, mask: .r8Unorm, indirect: .rgba16Float, alphaBlend: true)

        func makeCompute(_ name: String) throws -> MTLComputePipelineState {
            guard let fn = library.makeFunction(name: name) else { throw RendererError.functionMissing(name) }
            do {
                return try device.makeComputePipelineState(function: fn)
            } catch {
                throw RendererError.pipelineFailed("\(name): \(error.localizedDescription)")
            }
        }
        self.ssaoPipeline = try makeCompute("ssaoKernel")
        self.ssaoBlurPipeline = try makeCompute("ssaoBlurKernel")
        self.bloomDownsamplePipeline = try makeCompute("bloomDownsample")
        self.bloomUpsamplePipeline = try makeCompute("bloomUpsample")
        self.autoExposurePipeline = try makeCompute("autoExposureKernel")
        self.reflectionSSRPipeline = try makeCompute("reflectionSSRKernel")
        self.reflectionCubemapPipeline = try makeCompute("reflectionCubemapKernel")
        self.reflectionDenoisePipeline = try makeCompute("reflectionDenoiseKernel")
        self.m35GIPipeline = try makeCompute("m35GIKernel")
        self.m35GIBlurPipeline = try makeCompute("m35GIBlurKernel")

        func makeDepthState(_ label: String, compare: MTLCompareFunction, write: Bool) throws -> MTLDepthStencilState {
            let desc = MTLDepthStencilDescriptor()
            desc.label = label
            desc.depthCompareFunction = compare
            desc.isDepthWriteEnabled = write
            guard let state = device.makeDepthStencilState(descriptor: desc) else {
                throw RendererError.targetAllocationFailed(label)
            }
            return state
        }
        self.skyDepthState = try makeDepthState("M24 Sky Depth", compare: .always, write: false)
        self.meshDepthState = try makeDepthState("M24 Mesh Depth", compare: .less, write: true)
        self.shadowDepthState = try makeDepthState("M24 Shadow Depth", compare: .less, write: true)
        self.rainDepthState = try makeDepthState("M24 Rain Depth", compare: .lessEqual, write: false)
        self.environment = try M23EnvironmentCapture(device: device, library: library, quality: .high)

        func loadPNG(_ folder: String, _ name: String, srgb: Bool, mips: Bool) throws -> MTLTexture {
            let url = root.appendingPathComponent(folder).appendingPathComponent(name + ".png")
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw RendererError.targetAllocationFailed("missing source PNG \(folder)/\(name).png")
            }
            let options = M23TextureLibrary.options(srgb: srgb, generateMipmaps: mips)
            do {
                return try textureLoader.newTexture(URL: url, options: options)
            } catch {
                throw RendererError.targetAllocationFailed("texture \(name): \(error.localizedDescription)")
            }
        }
        func loadM21(_ quality: GraphicsQuality) throws -> M21TextureSet {
            let folder = "Vice/M21Assets/source"
            return M21TextureSet(
                worldAtlas: try loadPNG(folder, M21AssetCatalog.atlasAssetName(for: quality), srgb: true, mips: true),
                atlasNormalRough: try loadPNG(folder, M21AssetCatalog.normalRoughAssetName(for: quality), srgb: false, mips: true),
                atlasEmissive: try loadPNG(folder, M21AssetCatalog.emissiveAssetName(for: quality), srgb: true, mips: true),
                roadAlbedo: try loadPNG(folder, M21AssetCatalog.roadAlbedoAssetName(for: quality), srgb: true, mips: true),
                roadNormalRough: try loadPNG(folder, M21AssetCatalog.roadNormalRoughAssetName(for: quality), srgb: false, mips: true),
                sidewalkAlbedo: try loadPNG(folder, M21AssetCatalog.sidewalkAlbedoAssetName(for: quality), srgb: true, mips: true),
                sidewalkNormalRough: try loadPNG(folder, M21AssetCatalog.sidewalkNormalRoughAssetName(for: quality), srgb: false, mips: true),
                carPaintNormalRough: try loadPNG(folder, M21AssetCatalog.carPaintNormalRoughName, srgb: false, mips: true)
            )
        }
        func loadM23(_ quality: GraphicsQuality) throws -> M23TextureSet {
            let folder = "Vice/M23Assets/source"
            func tex(_ name: String, _ kind: M23AssetKind) throws -> MTLTexture {
                try loadPNG(folder, name, srgb: M23TextureRules.isSRGB(kind), mips: M23TextureRules.usesMipmaps(kind))
            }
            return M23TextureSet(
                worldAlbedo: try tex(M23AssetCatalog.worldAtlasName(for: quality), .worldAlbedo),
                worldNormal: try tex(M23AssetCatalog.worldNormalAssetName(for: quality), .worldNormal),
                worldORM: try tex(M23AssetCatalog.worldORMAssetName(for: quality), .worldORM),
                roadORM: try tex(M23AssetCatalog.roadORMAssetName(for: quality), .roadORM),
                sidewalkORM: try tex(M23AssetCatalog.sidewalkORMAssetName(for: quality), .sidewalkORM),
                carPaintORM: try tex(M23AssetCatalog.carPaintORMName, .carPaintORM),
                propsNormal: try tex(M23AssetCatalog.propsNormalAssetName(for: quality), .propsNormal),
                propsORM: try tex(M23AssetCatalog.propsORMAssetName(for: quality), .propsORM),
                characterAlbedo: try tex(M23AssetCatalog.characterAlbedoName, .characterAlbedo),
                characterNormal: try tex(M23AssetCatalog.characterNormalName, .characterNormal),
                characterORM: try tex(M23AssetCatalog.characterORMName, .characterORM),
                atlasORM: try tex(M23AssetCatalog.atlasORMAssetName(for: quality), .atlasORM)
            )
        }
        self.m21High = try loadM21(.high)
        self.m21Low = try loadM21(.low)
        self.m23High = try loadM23(.high)
        self.m23Low = try loadM23(.low)
        self.m22High = try loadPNG("Vice/M22Assets/source", M22AssetCatalog.propsAtlasName(for: .high), srgb: true, mips: true)
        self.m22Low = try loadPNG("Vice/M22Assets/source", M22AssetCatalog.propsAtlasName(for: .low), srgb: true, mips: true)
        self.m25SignHigh = try loadPNG("Vice/M25Assets/source", M25MaterialRules.signAtlasName(for: .high), srgb: true, mips: true)
        self.m25SignLow = try loadPNG("Vice/M25Assets/source", M25MaterialRules.signAtlasName(for: .low), srgb: true, mips: true)
        // M28 sculpted face and layered cloth atlases. History markers:
        // M27MaterialRules.faceAtlasName / clothAtlasName in "Vice/M27Assets/source";
        // M26MaterialRules.faceAtlasName(for:) in "Vice/M26Assets/source".
        self.m25FaceHigh = try loadPNG("Vice/M28Assets/source", M28MaterialRules.faceAtlasName(for: .high), srgb: true, mips: true)
        self.m25FaceLow = try loadPNG("Vice/M28Assets/source", M28MaterialRules.faceAtlasName(for: .low), srgb: true, mips: true)
        self.m27ClothHigh = try loadPNG("Vice/M28Assets/source", M28MaterialRules.clothAtlasName(for: .high), srgb: true, mips: true)
        self.m27ClothLow = try loadPNG("Vice/M28Assets/source", M28MaterialRules.clothAtlasName(for: .low), srgb: true, mips: true)

        func makeMesh(_ data: MeshData) -> HarnessMesh? {
            guard !data.vertices.isEmpty, !data.indices.isEmpty else { return nil }
            guard let vb = device.makeBuffer(bytes: data.vertices, length: MemoryLayout<MeshVertex>.stride * data.vertices.count, options: .storageModeShared),
                  let ib = device.makeBuffer(bytes: data.indices, length: MemoryLayout<UInt32>.stride * data.indices.count, options: .storageModeShared) else {
                return nil
            }
            return HarnessMesh(vertexBuffer: vb, indexBuffer: ib, indexCount: data.indices.count)
        }
        let protoData = ProceduralMesh.cityPrototypes()
        var builtProtos: [HarnessMesh?] = []
        builtProtos.reserveCapacity(CityProto.prototypeCount)
        for index in 0..<CityProto.prototypeCount {
            if index < protoData.count {
                builtProtos.append(makeMesh(protoData[index]))
            } else {
                builtProtos.append(nil)
            }
        }
        self.prototypeMeshes = builtProtos

        let skinData = M9SkinCatalog.buildAllMeshes()
        var builtSkin: [HarnessMesh?] = []
        for mesh in skinData {
            guard !mesh.vertices.isEmpty, !mesh.indices.isEmpty,
                  let vb = device.makeBuffer(bytes: mesh.vertices, length: MemoryLayout<M9SkinnedVertex>.stride * mesh.vertices.count, options: .storageModeShared),
                  let ib = device.makeBuffer(bytes: mesh.indices, length: MemoryLayout<UInt32>.stride * mesh.indices.count, options: .storageModeShared) else {
                builtSkin.append(nil)
                continue
            }
            builtSkin.append(HarnessMesh(vertexBuffer: vb, indexBuffer: ib, indexCount: mesh.indices.count))
        }
        self.skinnedMeshes = builtSkin
    }

    private func seedExposure(_ value: Float, texture: MTLTexture, commandBuffer: MTLCommandBuffer) {
        let pointer = exposureSeedBuffer.contents().bindMemory(to: Float.self, capacity: 1)
        pointer[0] = value
        guard let blit = commandBuffer.makeBlitCommandEncoder() else { return }
        blit.label = "Seed Exposure"
        blit.copy(
            from: exposureSeedBuffer, sourceOffset: 0,
            sourceBytesPerRow: 4, sourceBytesPerImage: 4,
            sourceSize: MTLSize(width: 1, height: 1, depth: 1),
            to: texture, destinationSlice: 0, destinationLevel: 0,
            destinationOrigin: MTLOrigin(x: 0, y: 0, z: 0)
        )
        blit.endEncoding()
    }

    func render(shot: M24SnapshotShot, quality: GraphicsQuality, debugView: Int, elapsed: Float) throws -> [UInt8] {
        let aspect = Float(width) / Float(max(height, 1))
        let eye = shot.camera
        let target = shot.target
        let forward = simd_normalize(target - eye)
        let right = simd_normalize(simd_cross(forward, SIMD3<Float>(0, 1, 0)))
        let up = simd_cross(right, forward)
        let view = makeLookAt(eye: eye, target: target, up: SIMD3<Float>(0, 1, 0))
        let fovY = shot.fovDegrees * Float.pi / 180.0
        let projection = makePerspective(fovYRadians: fovY, aspect: aspect, nearZ: 0.1, farZ: 900.0)
        let viewProjection = projection * view
        let invViewProjection = simd_inverse(viewProjection)
        let invProjection = simd_inverse(projection)

        // Same sky, weather, lighting and grade inputs as Renderer.swift.
        let timeOfDay = shot.timeOfDay
        let night = DayNightCycle.nightFactor(atTime: timeOfDay)
        let sunElev = DayNightCycle.sunElevation(atTime: timeOfDay)
        let rain = shot.rain
        let wetness = rain * 0.85
        let cloudCover = min(rain * 0.5 + 0.24, 0.75)
        let sky = DayNightCycle.state(atTime: timeOfDay)
        let keyDirection = simd_normalize(sky.keyDirection)
        let sunDirection = simd_normalize(sky.sunDirection)
        let m17Sky = M17SkyWeatherRules.look(
            timeOfDay: timeOfDay, nightFactor: night, sunElevation: sunElev,
            cloudCover: cloudCover, rain: rain, wetness: wetness, wind: 1.0
        )
        let overcast = min(max(cloudCover * 0.42, 0.0), 1.0)
        let dim = 1.0 - 0.42 * overcast
        let fogOvercast = SIMD3<Float>(0.30, 0.34, 0.43)
        let keyLit = sky.keyColor * dim
        let rimLit = sky.rimColor * dim
        let skyAmbLit = sky.skyAmbient * (1.0 - 0.26 * overcast)
        let groundAmbLit = sky.groundAmbient * (1.0 - 0.20 * overcast)
        let m23Light = M23LightingRules.lighting(
            timeOfDay: timeOfDay, nightFactor: night, sunElevation: sunElev, rain: rain, quality: quality
        )
        let m25Light = M26LightingRules.lighting(
            timeOfDay: timeOfDay, nightFactor: night, sunElevation: sunElev, rain: rain, quality: quality
        )
        let fogLit = m25Light.fogColor + (fogOvercast - m25Light.fogColor) * (overcast * 0.22)
        let fogDensity = m25Light.fogDensity * m17Sky.hazeScale
        let m15Sunset = max(0.0, 1.0 - abs(sunElev) * 2.2)
        let m14Grade = M14LookGrade.grade(timeOfDay: timeOfDay, nightFactor: night, sunset: m15Sunset)
        let m15Tint = M15LookRules.tint(timeOfDay: timeOfDay, nightFactor: night, sunset: m15Sunset, housing: quality)
        let m21Light = M21LightingRules.lighting(timeOfDay: timeOfDay, nightFactor: night, sunElevation: sunElev, quality: quality)
        let m21KeyLit = keyLit * SIMD3<Float>(
            1.0 + 0.16 * m21Light.keyWarmth,
            1.0 + 0.03 * m21Light.keyWarmth,
            1.0 - 0.12 * m21Light.keyWarmth
        )
        let cascadeResolutions = Array(quality.shadowResolutions.prefix(quality.shadowCascadeCount))
        let cascadeSetup = CascadeMath.fitCascades(
            cameraPosition: eye, cameraRight: right, cameraUp: up, cameraForward: forward,
            fovYRadians: fovY, aspect: aspect, nearPlane: 0.1,
            shadowDistance: quality.shadowDistance, lambda: 0.65,
            lightDirection: keyDirection, resolutions: cascadeResolutions
        )
        let cascadeCount = min(shadowTextures.count, quality.shadowCascadeCount)
        let postStrength = quality.postStrength
        let bloomScale = M16PerformanceGuard.bloomIntensityScale(quality: quality, enabled: true)

        var frame = FrameUniforms()
        frame.viewProjection = viewProjection
        frame.view = view
        frame.projection = projection
        frame.invViewProjection = invViewProjection
        frame.invProjection = invProjection
        frame.model = matrix_identity_float4x4
        frame.lightViewProjection0 = cascadeSetup.matrices[0]
        frame.lightViewProjection1 = cascadeSetup.matrices[1]
        frame.lightViewProjection2 = cascadeSetup.matrices[2]
        frame.cameraPosition = SIMD4<Float>(eye.x, eye.y, eye.z, 1.0)
        frame.cameraRight = SIMD4<Float>(right.x, right.y, right.z, 0.0)
        frame.cameraUp = SIMD4<Float>(up.x, up.y, up.z, 0.0)
        frame.cameraForward = SIMD4<Float>(forward.x, forward.y, forward.z, 0.0)
        frame.sunDirection = SIMD4<Float>(sunDirection.x, sunDirection.y, sunDirection.z, 0.0)
        frame.keyLightDirection = SIMD4<Float>(keyDirection.x, keyDirection.y, keyDirection.z, 0.0)
        frame.keyLightColor = SIMD4<Float>(m21KeyLit, 1.0)
        frame.rimLightColor = SIMD4<Float>(rimLit, 1.0)
        frame.skyAmbient = SIMD4<Float>(skyAmbLit, 1.0)
        frame.groundAmbient = SIMD4<Float>(groundAmbLit, 1.0)
        frame.misc = SIMD4<Float>(elapsed, tanf(fovY * 0.5), aspect, 1.0 / 60.0)
        frame.fogColor = SIMD4<Float>(fogLit, fogDensity * (1.0 + 0.10 * m14Grade.haze))
        frame.fogParams = SIMD4<Float>(
            sky.fogHeightFalloff,
            quality.tier == .high ? m14Grade.reflectionBoost : 0.0,
            Float(debugView),
            M26LightingRules.ssaoIndirectStrength
        )
        let m15MiddleTint = SIMD3<Float>(repeating: 1.0) + (m15Tint.horizonTint - SIMD3<Float>(repeating: 1.0)) * 0.35
        frame.skyHorizonColor = SIMD4<Float>(sky.horizonColor * m15Tint.horizonTint, 1.0)
        frame.skyMiddleColor = SIMD4<Float>(sky.middleColor * m15MiddleTint, 1.0)
        frame.skyZenithColor = SIMD4<Float>(sky.zenithColor, 1.0)
        frame.sunLowColor = SIMD4<Float>(sky.sunLowColor * m15Tint.horizonTint, 1.0)
        frame.sunHighColor = SIMD4<Float>(sky.sunHighColor * m15Tint.sunTint, 1.0)
        frame.oceanNearColor = SIMD4<Float>(sky.oceanNearColor, 1.0)
        frame.oceanFarColor = SIMD4<Float>(sky.oceanFarColor, 1.0)
        frame.hazeColor = SIMD4<Float>(sky.hazeColor * m15MiddleTint, 1.0)
        frame.skyParams = SIMD4<Float>(sky.sunRadius, sky.starIntensity, sky.sunIntensity * m15Tint.sunIntensityScale, m17Sky.glowBoost * m21Light.glowBoost)
        frame.cascadeSplits = cascadeSetup.splits
        frame.cascadeTexelSizes = cascadeSetup.texelSizes
        // shadowParams.w = 1 on medium/high: AgX, wider soft PCF, clustered
        // lights and glass/paint reflection composite. Low keeps 0 (ACES).
        frame.shadowParams = SIMD4<Float>(0.00035, 1.6, 1.0, quality == .low ? 0.0 : 1.0)
        let m25BloomIntensity = M26LightingRules.bloomIntensity(
            nightFactor: night, goldenHour: m25Light.goldenHour, rain: rain, quality: quality
        )
        frame.bloomParams = SIMD4<Float>(
            m25BloomIntensity * m15Tint.bloomBoost * m21Light.bloomScale,
            M26LightingRules.bloomThreshold,
            m14Grade.warmth,
            m14Grade.filmic
        )
        frame.exposureParams = SIMD4<Float>(sky.exposureBias, 1.0, 0.0, sky.exposureKey)
        frame.cycleParams = SIMD4<Float>(night, timeOfDay, sunElev, 1.0 - night)
        frame.weatherParams = SIMD4<Float>(rain, wetness, cloudCover, 0.0)
        frame.postParams = SIMD4<Float>(
            0.0,
            0.0,
            postStrength.z,
            M19ReflectionRules.reflectionStrength(quality: quality, postStrength: postStrength.w)
        )

        var m23 = M23Uniforms()
        m23.envParams = SIMD4<Float>(m23Light.environmentIntensity, Float(environment.mipCount), M23LightingRules.environmentRotation, 1.0)
        m23.materialParams = SIMD4<Float>(Float(M23MaterialRules.worldAtlasColumns), Float(M23MaterialRules.worldAtlasRows), M23MaterialRules.worldAtlasScale, Float(M23MaterialRules.characterAtlasColumns))
        m23.pbrParams = SIMD4<Float>(M23MaterialRules.roadNormalStrength, M23MaterialRules.sidewalkNormalStrength, M23MaterialRules.propsNormalStrength, M23MaterialRules.characterNormalStrength)
        m23.contactParams = SIMD4<Float>(M26LightingRules.contactShadowStrength, M26LightingRules.contactShadowRadius, M26LightingRules.contactShadowHeight, M26LightingRules.ssaoIndirectStrength)

        let m21 = quality == .low ? m21Low : m21High
        let m23Tex = quality == .low ? m23Low : m23High
        let m22Atlas = quality == .low ? m22Low : m22High
        let m25SignAtlas = quality == .low ? m25SignLow : m25SignHigh
        let m25FaceAtlas = quality == .low ? m25FaceLow : m25FaceHigh
        let m27ClothAtlas = quality == .low ? m27ClothLow : m27ClothHigh
        environment.updateQuality(quality)
        m23.envParams.y = Float(environment.mipCount)

        // Group city instances around the shot target, plus storefronts,
        // hero props, hero cars and pedestrians from the catalog.
        let center = CityPlan.chunkCoord(for: SIMD2<Float>(target.x, target.z))
        var grouped: [Int: [simd_float4x4]] = [:]
        let rowMin = max(0, center.row - 1)
        let rowMax = min(CityPlan.chunkCount - 1, center.row + 1)
        let colMin = max(0, center.col - 1)
        let colMax = min(CityPlan.chunkCount - 1, center.col + 1)
        if rowMin <= rowMax && colMin <= colMax {
            for row in rowMin...rowMax {
                for col in colMin...colMax {
                    if let spec = CityPlan.chunk(col: col, row: row) {
                        for inst in spec.instances {
                            grouped[inst.prototype, default: []].append(inst.transform)
                        }
                    }
                }
            }
        }
        for shop in ShopCatalog.all {
            let dx = shop.center.x - target.x
            let dz = shop.center.z - target.z
            if dx * dx + dz * dz > 190.0 * 190.0 { continue }
            grouped[CityProto.store(kind: shop.kind), default: []].append(
                CityPlan.yawTransform(position: shop.center, yaw: shop.facingYaw)
            )
        }
        for prop in shot.props {
            let matrix = CityPlan.yawTransform(
                position: SIMD3<Float>(prop.x, prop.y, prop.z), yaw: prop.yaw,
                scale: SIMD3<Float>(prop.scale, prop.scale, prop.scale)
            )
            grouped[prop.prototype, default: []].append(matrix)
        }
        for car in shot.cars {
            let kind = CarKind(rawValue: car.kind) ?? .coupe
            let def = CarCatalog.definition(for: kind)
            let body = CityPlan.yawTransform(position: SIMD3<Float>(car.x, car.y, car.z), yaw: car.yaw)
            // M34: damaged cars use the deformed body/roof prototypes instead of
            // pasted dent patches; police snapshot cars use the police body.
            let dmgProbe = VehicleDamageState(
                damage: car.damage, front: car.front, rear: car.rear,
                side: max(car.left, car.right), glass: car.damage * 0.8, engine: car.damage * 0.6,
                left: car.left, right: car.right, roof: car.roof
            )
            let dentVariant = M34DamagedVariant.variant(for: dmgProbe)
            let heroKind: CarKind = car.police ? .police : kind
            let bodyProto = CityProto.damagedCar(kindIndex: heroKind.rawValue, variant: dentVariant)
                ?? CityProto.car(kindIndex: heroKind.rawValue)
            grouped[bodyProto, default: []].append(body)
            let shadowMatrix = CityPlan.yawTransform(
                position: SIMD3<Float>(car.x, car.y + 0.014, car.z), yaw: car.yaw,
                scale: SIMD3<Float>(def.halfWidth * 1.72, 1.0, def.halfLength * 1.66)
            )
            grouped[M14PropKind.contactShadow.prototypeIndex, default: []].append(shadowMatrix)
            let bodyHalfW = def.halfWidth * 0.86
            // M30: wheels sit flush in the arches; wider SUV tyres.
            // M28 history marker: bodyHalfW - 0.02 - wheelWidth * 0.5
            // M31: shared wheel fit rules keep every tyre flush in its arch.
            let wheelWidth = M31VehicleCraft.wheelWidth(for: kind)
            let wheelX = M32BodyCraft.wheelTrackX(def: def, kind: kind)
            let axleZ = def.wheelbase * 0.5
            if def.isMotorcycle {
                for sz in [Float(-1.0), Float(1.0)] {
                    let wheel = VehiclePhysics.wheelMatrix(
                        x: 0.0, y: def.wheelRadius, z: sz * axleZ,
                        width: wheelWidth, radius: def.wheelRadius, spin: 0.0
                    )
                    grouped[CityProto.carWheel, default: []].append(body * wheel)
                }
            } else {
                for sx in [Float(-1.0), Float(1.0)] {
                    for sz in [Float(-1.0), Float(1.0)] {
                        let wheel = VehiclePhysics.wheelMatrix(
                            x: sx * wheelX, y: def.wheelRadius, z: sz * axleZ,
                            width: wheelWidth, radius: def.wheelRadius, spin: 0.0
                        )
                        grouped[CityProto.carWheel, default: []].append(body * wheel)
                    }
                }
            }
            let lampX = bodyHalfW * 0.66
            let lampZ = def.halfLength - 0.20
            for sx in [Float(-1.0), Float(1.0)] {
                let headLocal = VehiclePhysics.localMatrix(
                    x: sx * lampX, y: def.headlightY, z: lampZ,
                    scaleX: def.isMotorcycle ? 0.18 : 0.36,
                    scaleY: def.isMotorcycle ? 0.12 : 0.16,
                    scaleZ: 0.10
                )
                grouped[CityProto.headlight, default: []].append(body * headLocal)
                let tailLocal = VehiclePhysics.localMatrix(
                    x: sx * lampX, y: def.taillightY, z: -lampZ,
                    scaleX: 0.42, scaleY: 0.14, scaleZ: 0.09
                )
                grouped[CityProto.taillight, default: []].append(body * tailLocal)
            }
            // M29: visible damage for damaged-car close-ups.
            // M30: localized dents mirror the app renderer: shallow patches
            // hugging each panel, no raised roof slab and no giant oval blob.
            // M31: faceted folded panels on hood, trunk, doors and roof, formed
            // hanging bumpers, broken lamp clusters and shared wheel-fit rules.
            if car.damage > 0.01 || car.front > 0.01 || car.rear > 0.01 || car.left > 0.01 || car.right > 0.01 || car.roof > 0.01 {
                let dmg = VehicleDamageState(
                    damage: car.damage, front: car.front, rear: car.rear,
                    side: max(car.left, car.right), glass: car.damage * 0.8, engine: car.damage * 0.6,
                    left: car.left, right: car.right, roof: car.roof
                )
                let hoodTopY = M32BodyCraft.hoodY(for: kind)
                let roofY = M32BodyCraft.roofPanelY(for: kind, def: def)
                // M32 smooth concave dent bowls hugging each panel.
                if car.front >= 0.08 {
                    let hoodDent = VehiclePhysics.localMatrix(
                        x: bodyHalfW * 0.28, y: hoodTopY + 0.004, z: def.halfLength * 0.74,
                        scaleX: 0.74, scaleY: 0.085, scaleZ: 0.66
                    )
                    grouped[CityProto.m11Dent, default: []].append(body * hoodDent)
                    let cornerDent = VehiclePhysics.localMatrix(
                        x: bodyHalfW * 0.66, y: hoodTopY + 0.003, z: def.halfLength * 0.55,
                        scaleX: 0.40, scaleY: 0.065, scaleZ: 0.38
                    )
                    grouped[CityProto.m11Dent, default: []].append(body * cornerDent)
                }
                if car.rear >= 0.08 {
                    let deckDent = VehiclePhysics.localMatrix(
                        x: -bodyHalfW * 0.26, y: hoodTopY + 0.004, z: -def.halfLength * 0.74,
                        scaleX: 0.78, scaleY: 0.085, scaleZ: 0.66
                    )
                    grouped[CityProto.m11Dent, default: []].append(body * deckDent)
                    let cornerDent = VehiclePhysics.localMatrix(
                        x: bodyHalfW * 0.64, y: hoodTopY + 0.003, z: -def.halfLength * 0.57,
                        scaleX: 0.40, scaleY: 0.065, scaleZ: 0.36
                    )
                    grouped[CityProto.m11Dent, default: []].append(body * cornerDent)
                }
                let sideDentY = def.wheelRadius * 1.20 + def.bodyHeight * 0.20
                if car.left >= 0.08 {
                    for sz in [Float(-1.0), Float(1.0)] {
                        let sideZ = sz * def.halfLength * 0.20
                        let sideX = M32BodyCraft.bodySideX(
                            kind: kind, def: def, y: sideDentY, z: sideZ, axleZ: axleZ
                        )
                        let m = VehiclePhysics.localMatrix(
                            x: -(sideX + 0.003), y: sideDentY, z: sideZ,
                            scaleX: 0.085, scaleY: 0.72, scaleZ: 0.92
                        ) * m31RotationZ(Float.pi * 0.5)
                        grouped[CityProto.m11Dent, default: []].append(body * m)
                    }
                }
                if car.right >= 0.08 {
                    for sz in [Float(-1.0), Float(1.0)] {
                        let sideZ = sz * def.halfLength * 0.20
                        let sideX = M32BodyCraft.bodySideX(
                            kind: kind, def: def, y: sideDentY, z: sideZ, axleZ: axleZ
                        )
                        let m = VehiclePhysics.localMatrix(
                            x: sideX + 0.003, y: sideDentY, z: sideZ,
                            scaleX: 0.085, scaleY: 0.72, scaleZ: 0.92
                        ) * m31RotationZ(-Float.pi * 0.5)
                        grouped[CityProto.m11Dent, default: []].append(body * m)
                    }
                }
                if car.roof >= 0.25 {
                    // M33 pass 3: one irregular matte shadow patch above the
                    // roof skin; heavy damage only widens the same patch,
                    // never a second circular sticker.
                    let roofStrength = min(max((car.roof - 0.25) / 0.55, 0.0), 1.0)
                    var roofBoost: Float = 1.0
                    if car.roof >= 0.55 { roofBoost = 1.08 }
                    let m = VehiclePhysics.localMatrix(
                        x: 0.02, y: roofY + 0.004, z: -0.52,
                        scaleX: (1.05 + 0.15 * roofStrength) * roofBoost,
                        scaleY: 0.075 + 0.035 * roofStrength,
                        scaleZ: (1.55 + 0.20 * roofStrength) * roofBoost
                    ) * m32RotationY(0.06)
                    grouped[CityProto.m11Dent, default: []].append(body * m)
                }
                if dmg.glassCracked {
                    let m = VehiclePhysics.localMatrix(x: bodyHalfW * 0.90, y: def.headlightY + 0.34, z: -0.18, scaleX: 0.5, scaleY: 0.62, scaleZ: 1.0)
                    grouped[CityProto.m11GlassCrack, default: []].append(body * m)
                }
                if dmg.glassShattered {
                    let m = VehiclePhysics.localMatrix(x: -bodyHalfW * 0.90, y: def.headlightY + 0.34, z: -0.18, scaleX: 0.5, scaleY: 0.62, scaleZ: 1.0)
                    grouped[CityProto.m11GlassShattered, default: []].append(body * m)
                }
                if car.front >= 0.50 && M36FixRules.drawSeparateDamagedBumper {
                    let m = VehiclePhysics.localMatrix(
                        x: 0.0, y: M32BodyCraft.damagedBumperY(for: kind),
                        z: M32BodyCraft.damagedBumperCenterZ(def: def, front: true),
                        scaleX: M32BodyCraft.damagedBumperScaleX(def: def),
                        scaleY: M32BodyCraft.damagedBumperScaleY,
                        scaleZ: M32BodyCraft.damagedBumperScaleZ
                    )
                    grouped[CityProto.m11HangingBumper, default: []].append(body * m)
                }
                if car.rear >= 0.50 && M36FixRules.drawSeparateDamagedBumper {
                    let m = VehiclePhysics.localMatrix(
                        x: 0.0, y: M32BodyCraft.damagedBumperY(for: kind),
                        z: M32BodyCraft.damagedBumperCenterZ(def: def, front: false),
                        scaleX: M32BodyCraft.damagedBumperScaleX(def: def),
                        scaleY: M32BodyCraft.damagedBumperScaleY,
                        scaleZ: M32BodyCraft.damagedBumperScaleZ
                    ) * m32RotationY(Float.pi)
                    grouped[CityProto.m11HangingBumper, default: []].append(body * m)
                }
                if car.front >= 0.55 {
                    for sx in [Float(-1.0), Float(1.0)] {
                        let m = VehiclePhysics.localMatrix(
                            x: sx * bodyHalfW * 0.70, y: def.headlightY, z: def.halfLength + 0.006,
                            scaleX: 0.44, scaleY: 0.20, scaleZ: 0.10
                        )
                        grouped[CityProto.m11BrokenLamp, default: []].append(body * m)
                    }
                }
                if car.rear >= 0.55 {
                    for sx in [Float(-1.0), Float(1.0)] {
                        let m = VehiclePhysics.localMatrix(
                            x: sx * bodyHalfW * 0.68, y: def.taillightY, z: -(def.halfLength + 0.008),
                            scaleX: 0.46, scaleY: 0.24, scaleZ: 0.10
                        )
                        grouped[CityProto.m11BrokenLamp, default: []].append(body * m)
                    }
                }
            }
        }

        // M34 deterministic soft smoke billboards (tire, crash, engine, chimney).
        let smokePuffs = M37SnapshotCatalog.smokePuffs(for: shot.id)
        // M34: when a car carries a deformed body/roof variant, drop the old
        // pasted m11Dent patches so dents read from real geometry shading only.
        let shotUsesDeformedDents = shot.cars.contains { car in
            let probe = VehicleDamageState(
                damage: car.damage, front: car.front, rear: car.rear,
                side: max(car.left, car.right), glass: car.damage * 0.8, engine: car.damage * 0.6,
                left: car.left, right: car.right, roof: car.roof
            )
            return M34DamagedVariant.variant(for: probe) != .none
        }
        if shotUsesDeformedDents {
            grouped[CityProto.m11Dent] = []
        }

        // Skinned pedestrians from the catalog.
        var palettes: [simd_float4x4] = []
        var tints: [SIMD4<Float>] = []
        var pedStyles: [Int] = []
        let styleCount = max(skinnedMeshes.count, 1)
        // M28: solve each pedestrian with a varied natural idle pose (arm
        // bend, wrist relax, foot placement, hip shift, head turn) and upload
        // the real skinned bone palette. M27 history marker:
        // M27IdleRules.animation(seed:index:) was the previous stance.
        for (pedIndex, ped) in shot.peds.enumerated() {
            let seed = Float(ped.style) * 0.37 + 0.19
            let anim = M28IdleRules.animation(seed: seed, index: pedIndex)
            let pose = CharacterRig.solve(
                animation: anim,
                basePosition: SIMD3<Float>(ped.x, ped.y, ped.z),
                yaw: ped.yaw,
                profile: M20CrowdRules.bodyProfile(for: ped.style)
            )
            let palette = M9SkinCatalog.skinPalette(for: pose)
            for m in palette { palettes.append(m) }
            tints.append(SIMD4<Float>(ped.tint.x, ped.tint.y, ped.tint.z, 1.0))
            pedStyles.append(((ped.style % styleCount) + styleCount) % styleCount)
        }
        let paletteBuffer: MTLBuffer? = palettes.isEmpty ? nil : device.makeBuffer(bytes: palettes, length: MemoryLayout<simd_float4x4>.stride * palettes.count, options: .storageModeShared)
        let tintBuffer: MTLBuffer? = tints.isEmpty ? nil : device.makeBuffer(bytes: tints, length: MemoryLayout<SIMD4<Float>>.stride * tints.count, options: .storageModeShared)

        let rainStreaks: Int = (quality.supportsRain && rain > 0.02)
            ? min(M9PrototypeBudget.maxRainStreaksHigh, Int(Float(quality.maxRainStreaks) * max(rain, 0.25)))
            : 0

        // MARK: Frame 1 - full scene and post chain, auto exposure target.
        // M34: per-frame dynamic light table (car headlights and police bars).
        var carLights: [M34Light] = []
        var policeLights: [M34Light] = []
        for car in shot.cars {
            let fwd = VehiclePhysics.forward(yaw: car.yaw)
            let f3 = SIMD3<Float>(fwd.x, 0.0, fwd.y)
            let base = SIMD3<Float>(car.x, car.y + 0.72, car.z)
            carLights.append(M34Light(
                position: base + f3 * 1.9 + SIMD3<Float>(0, 0.05, 0), radius: 13.0,
                color: M34LightRig.headlight, intensity: 0.55 + 0.85 * night
            ))
            if car.police {
                let bar = SIMD3<Float>(base.x, car.y + 2.12, base.z)
                policeLights.append(M34Light(position: bar + SIMD3<Float>(-0.42, 0, 0), radius: 11.0, color: M34LightRig.policeRed, intensity: 1.15 + 0.65 * night))
                policeLights.append(M34Light(position: bar + SIMD3<Float>(0.42, 0, 0), radius: 11.0, color: M34LightRig.policeBlue, intensity: 1.15 + 0.65 * night))
            }
        }
        let m35Profile = M35QualityProfile.profile(for: quality)
        var m35ShadowTable = M35ShadowRules.build(
            lights: carLights + policeLights, camera: eye, count: m35Profile.localShadowLights
        )
        let m35ShadowMatrices = [
            m35ShadowTable.matrices.0, m35ShadowTable.matrices.1,
            m35ShadowTable.matrices.2, m35ShadowTable.matrices.3
        ]
        let m35ShadowParams = [
            m35ShadowTable.params.0, m35ShadowTable.params.1,
            m35ShadowTable.params.2, m35ShadowTable.params.3
        ]
        var m35Post = M35PostRules.build(
            profile: m35Profile, nightFactor: night, sunElevation: shot.sunElevation
        )
        var m35Probes = M35ProbeRules.build(profile: m35Profile, nightFactor: night, eye: eye)
        guard let commandBuffer = queue.makeCommandBuffer() else {
            throw RendererError.targetAllocationFailed("command buffer")
        }
        environment.capture(commandBuffer: commandBuffer, frameUniforms: &frame)

        // 1. Shadow cascades.
        for cascadeIndex in 0..<cascadeCount {
            let shadowTexture = shadowTextures[cascadeIndex]
            let pass = MTLRenderPassDescriptor()
            pass.depthAttachment.texture = shadowTexture
            pass.depthAttachment.loadAction = .clear
            pass.depthAttachment.storeAction = .store
            pass.depthAttachment.clearDepth = 1.0
            guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else {
                throw RendererError.targetAllocationFailed("shadow encoder")
            }
            encoder.label = "M24 Shadow Cascade \(cascadeIndex)"
            encoder.setViewport(MTLViewport(originX: 0, originY: 0, width: Double(shadowTexture.width), height: Double(shadowTexture.height), znear: 0, zfar: 1))
            encoder.setScissorRect(MTLScissorRect(x: 0, y: 0, width: shadowTexture.width, height: shadowTexture.height))
            encoder.setDepthStencilState(shadowDepthState)
            encoder.setRenderPipelineState(cityShadowPipeline)
            encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 2)
            var cascadeIndexValue = UInt32(cascadeIndex)
            encoder.setVertexBytes(&cascadeIndexValue, length: MemoryLayout<UInt32>.stride, index: 3)
            for (proto, matrices) in grouped {
                // M33 pass 5: smoke and fire never cast shadows; keeping the
                // soft translucent puffs out of the cascades removes shadow-map
                // self-acne stripes and heavy blue underside banding.
                if proto == CityProto.m11Smoke || proto == CityProto.m11Fire { continue }
                guard proto >= 0, proto < prototypeMeshes.count, let mesh = prototypeMeshes[proto] else { continue }
                guard let buffer = device.makeBuffer(bytes: matrices, length: MemoryLayout<simd_float4x4>.stride * matrices.count, options: .storageModeShared) else { continue }
                encoder.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
                encoder.setVertexBuffer(buffer, offset: 0, index: 1)
                encoder.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indexCount, indexType: .uint32, indexBuffer: mesh.indexBuffer, indexBufferOffset: 0, instanceCount: matrices.count)
            }
            if let paletteBuffer = paletteBuffer, !pedStyles.isEmpty {
                encoder.setRenderPipelineState(skinnedShadowPipeline)
                encoder.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 2)
                encoder.setVertexBytes(&cascadeIndexValue, length: MemoryLayout<UInt32>.stride, index: 3)
                encoder.setVertexBuffer(paletteBuffer, offset: 0, index: 1)
                for (i, style) in pedStyles.enumerated() {
                    guard style >= 0, style < skinnedMeshes.count, let mesh = skinnedMeshes[style] else { continue }
                    encoder.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
                    encoder.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indexCount, indexType: .uint32, indexBuffer: mesh.indexBuffer, indexBufferOffset: 0, instanceCount: 1, baseVertex: 0, baseInstance: i)
                }
            }
            encoder.endEncoding()
        }

        // 1b. M35 Phase 2 local light shadow tiles (medium/high only).
        if m35Profile.localShadowLights > 0 {
            for tile in 0..<M35ShadowRules.maxLocalLights {
                let param = m35ShadowParams[tile]
                if param.w < 0.5 { continue }
                let tileTexture = m35ShadowTiles[tile]
                let pass = MTLRenderPassDescriptor()
                pass.depthAttachment.texture = tileTexture
                pass.depthAttachment.loadAction = .clear
                pass.depthAttachment.storeAction = .store
                pass.depthAttachment.clearDepth = 1.0
                guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else {
                    throw RendererError.targetAllocationFailed("m35 shadow encoder")
                }
                encoder.label = "M35 Local Shadow \(tile)"
                encoder.setViewport(MTLViewport(originX: 0, originY: 0, width: Double(tileTexture.width), height: Double(tileTexture.height), znear: 0, zfar: 1))
                encoder.setScissorRect(MTLScissorRect(x: 0, y: 0, width: tileTexture.width, height: tileTexture.height))
                encoder.setDepthStencilState(shadowDepthState)
                encoder.setRenderPipelineState(cityShadowPipeline)
                var localFrame = frame
                localFrame.lightViewProjection0 = m35ShadowMatrices[tile]
                encoder.setVertexBytes(&localFrame, length: MemoryLayout<FrameUniforms>.stride, index: 2)
                var cascadeZero = UInt32(0)
                encoder.setVertexBytes(&cascadeZero, length: MemoryLayout<UInt32>.stride, index: 3)
                for (proto, matrices) in grouped {
                    if proto == CityProto.m11Smoke || proto == CityProto.m11Fire || CityProto.isLightPool(proto) { continue }
                    guard proto >= 0, proto < prototypeMeshes.count, let mesh = prototypeMeshes[proto] else { continue }
                    guard let buffer = device.makeBuffer(bytes: matrices, length: MemoryLayout<simd_float4x4>.stride * matrices.count, options: .storageModeShared) else { continue }
                    encoder.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
                    encoder.setVertexBuffer(buffer, offset: 0, index: 1)
                    encoder.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indexCount, indexType: .uint32, indexBuffer: mesh.indexBuffer, indexBufferOffset: 0, instanceCount: matrices.count)
                }
                encoder.endEncoding()
            }
        }

        // 2. HDR scene pass.
        let scenePass = MTLRenderPassDescriptor()
        scenePass.colorAttachments[0].texture = sceneDirect
        scenePass.colorAttachments[0].loadAction = .clear
        scenePass.colorAttachments[0].storeAction = .store
        scenePass.colorAttachments[0].clearColor = MTLClearColor(red: 0.012, green: 0.010, blue: 0.026, alpha: 1.0)
        scenePass.colorAttachments[1].texture = sceneMask
        scenePass.colorAttachments[1].loadAction = .clear
        scenePass.colorAttachments[1].storeAction = .store
        scenePass.colorAttachments[1].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        scenePass.colorAttachments[2].texture = sceneIndirect
        scenePass.colorAttachments[2].loadAction = .clear
        scenePass.colorAttachments[2].storeAction = .store
        scenePass.colorAttachments[2].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        scenePass.depthAttachment.texture = depthTexture
        scenePass.depthAttachment.loadAction = .clear
        scenePass.depthAttachment.storeAction = .store
        scenePass.depthAttachment.clearDepth = 1.0
        // M28: nearest lamp pools drive the shared warm lamp fill buffer.
        var m28LampMatrices: [simd_float4x4] = []
        for (proto, matrices) in grouped where CityProto.isLightPool(proto) {
            m28LampMatrices.append(contentsOf: matrices)
        }
        var m28Lamps = M28LampRules.nearest(from: m28LampMatrices, to: eye, nightFactor: night)
        var m28LampOverlay = m28Lamps
        m28LampOverlay.params.w = 1.0
        var m34Lights = M34LightRig.build(
            lamps: m28Lamps, eye: eye, nightFactor: night,
            carLights: carLights, policeLights: policeLights, quality: quality
        )
        guard let scene = commandBuffer.makeRenderCommandEncoder(descriptor: scenePass) else {
            throw RendererError.targetAllocationFailed("scene encoder")
        }
        scene.label = "M24 Scene"
        scene.setViewport(MTLViewport(originX: 0, originY: 0, width: Double(width), height: Double(height), znear: 0, zfar: 1))
        scene.setScissorRect(MTLScissorRect(x: 0, y: 0, width: width, height: height))

        scene.setDepthStencilState(skyDepthState)
        scene.setRenderPipelineState(skyPipeline)
        scene.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        scene.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        scene.setDepthStencilState(meshDepthState)
        scene.setRenderPipelineState(meshPipeline)
        scene.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 2)
        scene.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        scene.setFragmentBytes(&m23, length: MemoryLayout<M23Uniforms>.stride, index: 1)
        scene.setFragmentBytes(&m28Lamps, length: MemoryLayout<M28LampUniforms>.stride, index: 2)
        scene.setFragmentBytes(&m34Lights, length: MemoryLayout<M34LightTable>.stride, index: 3)
        scene.setFragmentBytes(&m35ShadowTable, length: MemoryLayout<M35LightShadowTable>.stride, index: 4)
        let m35ShadowFallback = m35ShadowTiles[0]
        for tile in 0..<3 {
            scene.setFragmentTexture(m35ShadowTiles[tile], index: 28 + tile)
        }
        let fallbackShadow = shadowTextures[cascadeCount - 1]
        for index in 0..<3 {
            scene.setFragmentTexture(index < cascadeCount ? shadowTextures[index] : fallbackShadow, index: index)
        }
        scene.setFragmentTexture(detailTexture, index: 3)
        scene.setFragmentTexture(m21.worldAtlas, index: 4)
        scene.setFragmentTexture(m21.roadAlbedo, index: 5)
        scene.setFragmentTexture(m21.roadNormalRough, index: 6)
        scene.setFragmentTexture(m21.sidewalkAlbedo, index: 7)
        scene.setFragmentTexture(m21.sidewalkNormalRough, index: 8)
        scene.setFragmentTexture(m21.atlasNormalRough, index: 9)
        scene.setFragmentTexture(m21.atlasEmissive, index: 10)
        scene.setFragmentTexture(m21.carPaintNormalRough, index: 11)
        scene.setFragmentTexture(m22Atlas, index: 12)
        scene.setFragmentTexture(environment.cubemap, index: 13)
        scene.setFragmentTexture(m23Tex.worldAlbedo, index: 14)
        scene.setFragmentTexture(m23Tex.worldNormal, index: 15)
        scene.setFragmentTexture(m23Tex.worldORM, index: 16)
        scene.setFragmentTexture(m23Tex.roadORM, index: 17)
        scene.setFragmentTexture(m23Tex.sidewalkORM, index: 18)
        scene.setFragmentTexture(m23Tex.carPaintORM, index: 19)
        scene.setFragmentTexture(m23Tex.propsNormal, index: 20)
        scene.setFragmentTexture(m23Tex.propsORM, index: 21)
        scene.setFragmentTexture(m27ClothAtlas, index: 22)
        scene.setFragmentTexture(m23Tex.characterNormal, index: 23)
        scene.setFragmentTexture(m23Tex.characterORM, index: 24)
        scene.setFragmentTexture(m23Tex.atlasORM, index: 25)
        scene.setFragmentTexture(m25SignAtlas, index: 26)
        scene.setFragmentTexture(m25FaceAtlas, index: 27)

        for (proto, matrices) in grouped {
            // M27: lamp pools draw later in their own additive pass.
            if CityProto.isLightPool(proto) { continue }
            guard proto >= 0, proto < prototypeMeshes.count, let mesh = prototypeMeshes[proto] else { continue }
            guard let buffer = device.makeBuffer(bytes: matrices, length: MemoryLayout<simd_float4x4>.stride * matrices.count, options: .storageModeShared) else { continue }
            scene.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
            scene.setVertexBuffer(buffer, offset: 0, index: 1)
            scene.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indexCount, indexType: .uint32, indexBuffer: mesh.indexBuffer, indexBufferOffset: 0, instanceCount: matrices.count)
        }

        if let paletteBuffer = paletteBuffer, let tintBuffer = tintBuffer, !pedStyles.isEmpty {
            scene.setRenderPipelineState(skinnedPipeline)
            scene.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 2)
            scene.setVertexBuffer(paletteBuffer, offset: 0, index: 1)
            scene.setVertexBuffer(tintBuffer, offset: 0, index: 3)
            for (i, style) in pedStyles.enumerated() {
                guard style >= 0, style < skinnedMeshes.count, let mesh = skinnedMeshes[style] else { continue }
                scene.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
                scene.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indexCount, indexType: .uint32, indexBuffer: mesh.indexBuffer, indexBufferOffset: 0, instanceCount: 1, baseVertex: 0, baseInstance: i)
            }
            scene.setRenderPipelineState(meshPipeline)
        }

        // M27 additive lamp pool pass: after all opaque city, skinned and
        // character instances, with depth test and no depth write. M28 also
        // re-draws the storefront prototypes here so flag-29 Tide Mart glass
        // panes add subtle fresnel reflection over the visible interior.
        func isM28OverlayProto(_ proto: Int) -> Bool {
            CityProto.isLightPool(proto)
                || proto == CityProto.storeConvenience
                || proto == CityProto.storeHardware
                || proto == CityProto.storeClothing
                || proto == CityProto.storeGarage
        }
        var poolMatricesList: [(Int, [simd_float4x4])] = []
        for (proto, matrices) in grouped where isM28OverlayProto(proto) {
            poolMatricesList.append((proto, matrices))
        }
        if !poolMatricesList.isEmpty {
            scene.setDepthStencilState(rainDepthState)
            scene.setRenderPipelineState(poolPipeline)
            scene.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 2)
            scene.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
            scene.setFragmentBytes(&m28LampOverlay, length: MemoryLayout<M28LampUniforms>.stride, index: 2)
            scene.setFragmentBytes(&m34Lights, length: MemoryLayout<M34LightTable>.stride, index: 3)
            scene.setFragmentBytes(&m35ShadowTable, length: MemoryLayout<M35LightShadowTable>.stride, index: 4)
            for tile in 0..<3 {
                scene.setFragmentTexture(m35ShadowTiles[tile], index: 28 + tile)
            }
            let m35PoolFallback = m35ShadowTiles[0]
            _ = m35PoolFallback
            for (proto, matrices) in poolMatricesList {
                guard proto >= 0, proto < prototypeMeshes.count, let mesh = prototypeMeshes[proto] else { continue }
                guard let buffer = device.makeBuffer(bytes: matrices, length: MemoryLayout<simd_float4x4>.stride * matrices.count, options: .storageModeShared) else { continue }
                scene.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
                scene.setVertexBuffer(buffer, offset: 0, index: 1)
                scene.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indexCount, indexType: .uint32, indexBuffer: mesh.indexBuffer, indexBufferOffset: 0, instanceCount: matrices.count)
            }
            scene.setFragmentBytes(&m28Lamps, length: MemoryLayout<M28LampUniforms>.stride, index: 2)
            scene.setFragmentBytes(&m34Lights, length: MemoryLayout<M34LightTable>.stride, index: 3)
            scene.setDepthStencilState(meshDepthState)
            scene.setRenderPipelineState(meshPipeline)
        }

        // M34 blended glass pass (medium/high): re-draws prototypes with the
        // glass fragment discarding opaque pixels, depth test read-only.
        let m34Profile = M34QualityProfile.profile(for: quality)
        if m34Profile.clusteredLights {
            scene.setDepthStencilState(rainDepthState)
            scene.setRenderPipelineState(glassPipeline)
            scene.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 2)
            scene.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
            scene.setFragmentBytes(&m34Lights, length: MemoryLayout<M34LightTable>.stride, index: 1)
            scene.setFragmentTexture(environment.cubemap, index: 0)
            for (proto, matrices) in grouped {
                if CityProto.isLightPool(proto) || proto == CityProto.m11Smoke { continue }
                guard proto >= 0, proto < prototypeMeshes.count, let mesh = prototypeMeshes[proto] else { continue }
                guard let buffer = device.makeBuffer(bytes: matrices, length: MemoryLayout<simd_float4x4>.stride * matrices.count, options: .storageModeShared) else { continue }
                scene.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
                scene.setVertexBuffer(buffer, offset: 0, index: 1)
                scene.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indexCount, indexType: .uint32, indexBuffer: mesh.indexBuffer, indexBufferOffset: 0, instanceCount: matrices.count)
            }
            scene.setDepthStencilState(meshDepthState)
        }

        if rainStreaks > 0 {
            scene.setDepthStencilState(rainDepthState)
            scene.setRenderPipelineState(rainPipeline)
            scene.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
            scene.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
            scene.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: rainStreaks * 6)
        }

        // M34 soft smoke billboards: drawn inside the opaque scene pass after
        // glass and rain so the hardware depth test handles occlusion and the
        // smoke never feeds the bloom pass.
        if !smokePuffs.isEmpty,
           let puffBuffer = device.makeBuffer(
               bytes: smokePuffs,
               length: MemoryLayout<M34SmokePuffInstance>.stride * smokePuffs.count,
               options: .storageModeShared
           ) {
            scene.setDepthStencilState(rainDepthState)
            scene.setRenderPipelineState(smokePipeline)
            scene.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
            scene.setVertexBuffer(puffBuffer, offset: 0, index: 1)
            scene.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
            scene.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: smokePuffs.count)
            scene.setDepthStencilState(meshDepthState)
        }
        scene.endEncoding()

        // 2b. M35 Phase 2 SSGI: half-res gather and denoise, medium/high only.
        if m35Profile.giTaps > 0 {
            var giU = M35GIUniforms()
            giU.invViewProjection = invViewProjection
            giU.viewProjection = viewProjection
            giU.cameraPosition = SIMD4<Float>(eye.x, eye.y, eye.z, 1.0)
            giU.params0 = SIMD4<Float>(Float(width), Float(height), Float(m35GIRaw.width), Float(m35GIRaw.height))
            giU.params1 = SIMD4<Float>(elapsed, 3.5, M35PostRules.giStrength(profile: m35Profile), Float(m35Profile.giTaps))
            giU.params2 = SIMD4<Float>(0.1, 900.0, 0.02, 0.0)
            if let enc = commandBuffer.makeComputeCommandEncoder() {
                enc.label = "M35 SSGI"
                enc.setComputePipelineState(m35GIPipeline)
                enc.setTexture(sceneDirect, index: 0)
                enc.setTexture(depthTexture, index: 1)
                enc.setTexture(m35GIRaw, index: 2)
                enc.setBytes(&giU, length: MemoryLayout<M35GIUniforms>.stride, index: 0)
                enc.dispatchThreadgroups(
                    MTLSize(width: (m35GIRaw.width + 7) / 8, height: (m35GIRaw.height + 7) / 8, depth: 1),
                    threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)
                )
                enc.endEncoding()
            }
            if let enc = commandBuffer.makeComputeCommandEncoder() {
                enc.label = "M35 SSGI Denoise"
                enc.setComputePipelineState(m35GIBlurPipeline)
                enc.setTexture(m35GIRaw, index: 0)
                enc.setTexture(m35GIBlur, index: 1)
                enc.setBytes(&giU, length: MemoryLayout<M35GIUniforms>.stride, index: 0)
                enc.dispatchThreadgroups(
                    MTLSize(width: (m35GIBlur.width + 7) / 8, height: (m35GIBlur.height + 7) / 8, depth: 1),
                    threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)
                )
                enc.endEncoding()
            }
        }

        // 3. Reflections: High SSR half res, Low cubemap quarter res.
        let useCubemap = quality == .low
        let reflectionRaw = useCubemap ? reflectionLowRaw : reflectionHighRaw
        let reflectionBlur = useCubemap ? reflectionLowBlur : reflectionHighBlur
        var reflectionUniforms = ReflectionUniforms()
        reflectionUniforms.viewProjection = viewProjection
        reflectionUniforms.invViewProjection = invViewProjection
        reflectionUniforms.view = view
        reflectionUniforms.projection = projection
        reflectionUniforms.invProjection = invProjection
        reflectionUniforms.cameraPosition = SIMD4<Float>(eye.x, eye.y, eye.z, 1.0)
        reflectionUniforms.params0 = SIMD4<Float>(Float(width), Float(height), Float(reflectionRaw.width), Float(reflectionRaw.height))
        reflectionUniforms.params1 = SIMD4<Float>(elapsed, 0.0, 120.0, 0.03)
        reflectionUniforms.params2 = SIMD4<Float>(2.5, Float(debugView), 1.35, M19ReflectionRules.usesBoxDenoise(quality: quality) ? 1.0 : 0.0)
        if let enc = commandBuffer.makeComputeCommandEncoder() {
            enc.label = useCubemap ? "M24 Reflections Cubemap" : "M24 Reflections SSR"
            enc.setComputePipelineState(useCubemap ? reflectionCubemapPipeline : reflectionSSRPipeline)
            enc.setTexture(sceneDirect, index: 0)
            enc.setTexture(depthTexture, index: 1)
            enc.setTexture(reflectionRaw, index: 2)
            enc.setTexture(sceneMask, index: 3)
            enc.setTexture(environment.cubemap, index: 4)
            enc.setBytes(&reflectionUniforms, length: MemoryLayout<ReflectionUniforms>.stride, index: 0)
            enc.setBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 1)
            enc.setBytes(&m23, length: MemoryLayout<M23Uniforms>.stride, index: 2)
            enc.dispatchThreadgroups(
                MTLSize(width: (reflectionRaw.width + 7) / 8, height: (reflectionRaw.height + 7) / 8, depth: 1),
                threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)
            )
            enc.endEncoding()
        }
        if let enc = commandBuffer.makeComputeCommandEncoder() {
            enc.label = "M24 Reflection Denoise"
            enc.setComputePipelineState(reflectionDenoisePipeline)
            enc.setTexture(reflectionRaw, index: 0)
            enc.setTexture(depthTexture, index: 1)
            enc.setTexture(reflectionBlur, index: 2)
            enc.setBytes(&reflectionUniforms, length: MemoryLayout<ReflectionUniforms>.stride, index: 0)
            enc.dispatchThreadgroups(
                MTLSize(width: (reflectionRaw.width + 7) / 8, height: (reflectionRaw.height + 7) / 8, depth: 1),
                threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)
            )
            enc.endEncoding()
        }

        // 4. SSAO + blur.
        let halfW = ssaoRaw.width
        let halfH = ssaoRaw.height
        if let enc = commandBuffer.makeComputeCommandEncoder() {
            enc.label = "M24 SSAO"
            enc.setComputePipelineState(ssaoPipeline)
            enc.setTexture(depthTexture, index: 0)
            enc.setTexture(ssaoRaw, index: 1)
            var u = SSAOUniforms()
            u.view = view
            u.projection = projection
            u.invProjection = invProjection
            u.params0 = SIMD4<Float>(
                M26LightingRules.ssaoRadius, M26LightingRules.ssaoBias,
                M26LightingRules.ssaoIntensity, Float(M26LightingRules.ssaoSamples(for: quality))
            )
            u.params1 = SIMD4<Float>(Float(width), Float(height), Float(halfW), Float(halfH))
            enc.setBytes(&u, length: MemoryLayout<SSAOUniforms>.stride, index: 0)
            enc.dispatchThreadgroups(MTLSize(width: (halfW + 7) / 8, height: (halfH + 7) / 8, depth: 1), threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
            enc.endEncoding()
        }
        if let enc = commandBuffer.makeComputeCommandEncoder() {
            enc.label = "M24 SSAO Blur"
            enc.setComputePipelineState(ssaoBlurPipeline)
            enc.setTexture(ssaoRaw, index: 0)
            enc.setTexture(depthTexture, index: 1)
            enc.setTexture(ssaoBlur, index: 2)
            var u = SSAOBlurUniforms()
            u.params0 = SIMD4<Float>(Float(halfW), Float(halfH), Float(width), Float(height))
            u.params1 = SIMD4<Float>(0.1, 900.0, 2.5, 0.0)
            enc.setBytes(&u, length: MemoryLayout<SSAOBlurUniforms>.stride, index: 0)
            enc.dispatchThreadgroups(MTLSize(width: (halfW + 7) / 8, height: (halfH + 7) / 8, depth: 1), threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
            enc.endEncoding()
        }

        // 5. Bloom chain.
        let mipCount = min(M26LightingRules.bloomMipCount(for: quality), bloomDown.count)
        if mipCount >= 2, bloomUp.count >= mipCount - 1 {
            if let enc = commandBuffer.makeComputeCommandEncoder() {
                enc.label = "M24 Bloom Downsample"
                enc.setComputePipelineState(bloomDownsamplePipeline)
                for level in 0..<mipCount {
                    let source = level == 0 ? sceneDirect : bloomDown[level - 1]
                    let destination = bloomDown[level]
                    var uniforms = BloomUniforms()
                    uniforms.params0 = SIMD4<Float>(
                        1.0 / Float(max(source.width, 1)),
                        1.0 / Float(max(source.height, 1)),
                        M26LightingRules.bloomThreshold,
                        level == 0 ? 1.0 : 0.0
                    )
                    uniforms.params1 = SIMD4<Float>(0, 0, 0, 0)
                    enc.setTexture(source, index: 0)
                    enc.setTexture(destination, index: 1)
                    enc.setBytes(&uniforms, length: MemoryLayout<BloomUniforms>.stride, index: 0)
                    enc.dispatchThreadgroups(
                        MTLSize(width: (destination.width + 7) / 8, height: (destination.height + 7) / 8, depth: 1),
                        threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)
                    )
                    if level < mipCount - 1 {
                        enc.memoryBarrier(scope: .textures)
                    }
                }
                enc.endEncoding()
            }
            if let enc = commandBuffer.makeComputeCommandEncoder() {
                enc.label = "M24 Bloom Upsample"
                enc.setComputePipelineState(bloomUpsamplePipeline)
                for level in stride(from: mipCount - 2, through: 0, by: -1) {
                    let source = level == mipCount - 2 ? bloomDown[mipCount - 1] : bloomUp[level + 1]
                    let base = bloomDown[level]
                    let destination = bloomUp[level]
                    var uniforms = BloomUniforms()
                    uniforms.params0 = SIMD4<Float>(1.0 / Float(max(source.width, 1)), 1.0 / Float(max(source.height, 1)), 0, 0)
                    uniforms.params1 = SIMD4<Float>(1.0, 1.0, 0, 0)
                    enc.setTexture(source, index: 0)
                    enc.setTexture(base, index: 1)
                    enc.setTexture(destination, index: 2)
                    enc.setBytes(&uniforms, length: MemoryLayout<BloomUniforms>.stride, index: 0)
                    enc.dispatchThreadgroups(
                        MTLSize(width: (destination.width + 7) / 8, height: (destination.height + 7) / 8, depth: 1),
                        threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1)
                    )
                    if level > 0 {
                        enc.memoryBarrier(scope: .textures)
                    }
                }
                enc.endEncoding()
            }
        }
        let bloomResult = bloomUp[0]

        // 6. Auto exposure: seed 1.0 into exposureA, read exposureA, write
        // exposureB and telemetry. The target is seeded into exposureA for
        // the tone map pass.
        seedExposure(1.0, texture: exposureA, commandBuffer: commandBuffer)
        if let enc = commandBuffer.makeComputeCommandEncoder() {
            enc.label = "M24 Auto Exposure"
            enc.setComputePipelineState(autoExposurePipeline)
            enc.setTexture(sceneDirect, index: 0)
            enc.setTexture(exposureA, index: 1)
            enc.setTexture(exposureB, index: 2)
            var u = ExposureUniforms()
            u.params0 = SIMD4<Float>(0.1, sky.exposureKey, 0.25, 4.0)
            u.params1 = SIMD4<Float>(2.2, 1.1, 1.0, 0.0)
            enc.setBytes(&u, length: MemoryLayout<ExposureUniforms>.stride, index: 0)
            enc.setBuffer(telemetryBuffer, offset: 0, index: 1)
            enc.dispatchThreadgroups(MTLSize(width: 1, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: 256, height: 1, depth: 1))
            enc.endEncoding()
        }
        commandBuffer.commit()
        commandBuffer.waitUntilCompleted()
        if let error = commandBuffer.error {
            throw RendererError.pipelineFailed("frame 1: \(error.localizedDescription)")
        }
        let telemetry = telemetryBuffer.contents().bindMemory(to: Float.self, capacity: 4)
        var targetExposure = telemetry[2]
        if !(targetExposure > 0.01) || !(targetExposure < 64.0) {
            targetExposure = 1.0
        }
        // M24: a fixed time-of-day exposure curve keeps the look consistent
        // across shots: bright daylight, a short dusk ramp and a balanced
        // night exposure so streets, lamps and lit windows all read.
        let m24Night = min(max(night, 0.0), 1.0)
        let m24Knob = 1.0 - powf(1.0 - m24Night, 2.2)
        targetExposure = 0.46 * (1.0 - m24Knob) + 0.30 * m24Knob

        // MARK: Frame 2 - seed the target exposure, tone map and read back.
        guard let toneBuffer = queue.makeCommandBuffer() else {
            throw RendererError.targetAllocationFailed("tone command buffer")
        }
        seedExposure(targetExposure, texture: exposureA, commandBuffer: toneBuffer)
        let useFXAA = quality != .low
        let present = MTLRenderPassDescriptor()
        present.colorAttachments[0].texture = useFXAA ? aaTexture : outputTexture
        present.colorAttachments[0].loadAction = .clear
        present.colorAttachments[0].storeAction = .store
        present.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        guard let tone = toneBuffer.makeRenderCommandEncoder(descriptor: present) else {
            throw RendererError.targetAllocationFailed("tone encoder")
        }
        tone.label = "M24 Tone Map"
        tone.setRenderPipelineState(toneMapPipeline)
        tone.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        tone.setFragmentTexture(sceneDirect, index: 0)
        tone.setFragmentTexture(ssaoBlur, index: 1)
        tone.setFragmentTexture(bloomResult, index: 2)
        tone.setFragmentTexture(exposureA, index: 3)
        tone.setFragmentTexture(reflectionBlur, index: 4)
        tone.setFragmentTexture(depthTexture, index: 5)
        tone.setFragmentTexture(sceneMask, index: 6)
        tone.setFragmentTexture(sceneIndirect, index: 7)
        tone.setFragmentTexture(m35GIBlur, index: 8)
        tone.setFragmentBytes(&m35Post, length: MemoryLayout<M35PostUniforms>.stride, index: 1)
        tone.setFragmentBytes(&m35Probes, length: MemoryLayout<M35ProbeTable>.stride, index: 2)
        tone.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        tone.endEncoding()
        if useFXAA {
            let fx = MTLRenderPassDescriptor()
            fx.colorAttachments[0].texture = outputTexture
            fx.colorAttachments[0].loadAction = .dontCare
            fx.colorAttachments[0].storeAction = .store
            guard let fxEnc = toneBuffer.makeRenderCommandEncoder(descriptor: fx) else {
                throw RendererError.targetAllocationFailed("M37 FXAA encoder")
            }
            fxEnc.label = "M37 FXAA"
            fxEnc.setRenderPipelineState(fxaaPipeline)
            fxEnc.setFragmentTexture(aaTexture, index: 0)
            var fxParams = SIMD4<Float>(1.0 / Float(max(width, 1)), 1.0 / Float(max(height, 1)), 1.0, 0.0)
            fxEnc.setFragmentBytes(&fxParams, length: MemoryLayout<SIMD4<Float>>.stride, index: 0)
            fxEnc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            fxEnc.endEncoding()
        }
        guard let blit = toneBuffer.makeBlitCommandEncoder() else {
            throw RendererError.targetAllocationFailed("readback blit encoder")
        }
        blit.label = "M24 Readback"
        blit.copy(
            from: outputTexture, sourceSlice: 0, sourceLevel: 0,
            sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: width, height: height, depth: 1),
            to: readbackBuffer, destinationOffset: 0,
            destinationBytesPerRow: width * 4,
            destinationBytesPerImage: width * height * 4
        )
        blit.endEncoding()
        toneBuffer.commit()
        toneBuffer.waitUntilCompleted()
        if let error = toneBuffer.error {
            throw RendererError.pipelineFailed("frame 2: \(error.localizedDescription)")
        }

        let length = width * height * 4
        let pointer = readbackBuffer.contents().bindMemory(to: UInt8.self, capacity: length)
        return Array(UnsafeBufferPointer(start: pointer, count: length))
    }
}

func writePNG(_ bytes: [UInt8], width: Int, height: Int, to url: URL) throws {
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bitmapFormat: .alphaNonpremultiplied,
        bytesPerRow: width * 4, bitsPerPixel: 32
    ), let data = rep.bitmapData else {
        throw RendererError.targetAllocationFailed("bitmap rep")
    }
    bytes.withUnsafeBytes { raw in
        if let base = raw.baseAddress {
            memcpy(data, base, min(raw.count, width * height * 4))
        }
    }
    guard let png = rep.representation(using: .png, properties: [:]) else {
        throw RendererError.targetAllocationFailed("png encode")
    }
    try png.write(to: url)
}

struct PictureStats {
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

/// M24 debug view 8: left half Low, right half High, with a thin divider.
func m32RotationY(_ angle: Float) -> simd_float4x4 {
    let c = cosf(angle)
    let s = sinf(angle)
    return simd_float4x4(columns: (
        SIMD4<Float>(c, 0.0, -s, 0.0),
        SIMD4<Float>(0.0, 1.0, 0.0, 0.0),
        SIMD4<Float>(s, 0.0, c, 0.0),
        SIMD4<Float>(0.0, 0.0, 0.0, 1.0)
    ))
}

func m31RotationZ(_ angle: Float) -> simd_float4x4 {
    let c = cosf(angle)
    let s = sinf(angle)
    return simd_float4x4(columns: (
        SIMD4<Float>(c, s, 0.0, 0.0),
        SIMD4<Float>(-s, c, 0.0, 0.0),
        SIMD4<Float>(0.0, 0.0, 1.0, 0.0),
        SIMD4<Float>(0.0, 0.0, 0.0, 1.0)
    ))
}

func combineLowHigh(low: [UInt8], high: [UInt8], width: Int, height: Int) -> [UInt8] {
    var out = low
    let half = width / 2
    let divider = max(1, width / 320)
    low.withUnsafeBufferPointer { lowBuf in
        high.withUnsafeBufferPointer { highBuf in
            out.withUnsafeMutableBufferPointer { outBuf in
                guard let l = lowBuf.baseAddress, let h = highBuf.baseAddress, let o = outBuf.baseAddress else { return }
                for y in 0..<height {
                    let row = y * width * 4
                    for x in half..<width {
                        let i = row + x * 4
                        o[i] = h[i]
                        o[i + 1] = h[i + 1]
                        o[i + 2] = h[i + 2]
                        o[i + 3] = h[i + 3]
                    }
                    for x in max(0, half - divider / 2)..<min(width, half + divider - divider / 2) {
                        let i = row + x * 4
                        o[i] = 255
                        o[i + 1] = 255
                        o[i + 2] = 255
                        o[i + 3] = 255
                    }
                }
            }
        }
    }
    return out
}

func main() {
    var metallibPath = "/tmp/Shaders.metallib"
    var outDir = "/tmp/m23-shots"
    var probe = false
    var limit: Int? = nil
    var only: String? = nil
    var qualityOverride: GraphicsQuality? = nil
    var args = CommandLine.arguments.dropFirst()
    while let arg = args.popFirst() {
        switch arg {
        case "--metallib": if let v = args.popFirst() { metallibPath = v }
        case "--out": if let v = args.popFirst() { outDir = v }
        case "--probe": probe = true
        case "--limit": if let v = args.popFirst(), let n = Int(v) { limit = max(1, n) }
        case "--only": if let v = args.popFirst() { only = v }
        case "--quality":
            if let v = args.popFirst(), let q = GraphicsQuality(rawValue: v) { qualityOverride = q }
        default: break
        }
    }
    guard let device = MTLCreateSystemDefaultDevice() else {
        print("M23Snapshots: no Metal device available")
        exit(1)
    }
    print("M23Snapshots: device \(device.name)")
    let library: MTLLibrary
    do {
        library = try device.makeLibrary(URL: URL(fileURLWithPath: metallibPath))
    } catch {
        print("M23Snapshots: cannot load metallib \(metallibPath): \(error.localizedDescription)")
        exit(1)
    }
    let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let outURL = URL(fileURLWithPath: outDir)
    do {
        try FileManager.default.createDirectory(at: outURL, withIntermediateDirectories: true)
        let renderer = try M23SnapshotRenderer(
            device: device, library: library, root: root,
            width: M37SnapshotCatalog.width3D, height: M37SnapshotCatalog.height3D
        )
        var shots = M37SnapshotCatalog.shots
        var uiShots = M37SnapshotCatalog.uiShots
        if let only = only {
            shots = shots.filter { $0.id.contains(only) }
            uiShots = uiShots.filter { $0.id.contains(only) }
        }
        if let limit = limit {
            let total = shots.count + uiShots.count
            if total > limit {
                let take3D = min(shots.count, limit)
                let remain = limit - take3D
                shots = Array(shots.prefix(take3D))
                uiShots = Array(uiShots.prefix(max(0, remain)))
            }
        }
        var manifest: [[String: Any]] = []
        let total = shots.count + uiShots.count
        var done = 0
        for (index, shot) in shots.enumerated() {
            let elapsed = Float(index) * 0.37
            var bytes: [UInt8]
            if shot.debugView == 8 {
                let lowBytes = try renderer.render(shot: shot, quality: .low, debugView: 0, elapsed: elapsed)
                let highBytes = try renderer.render(shot: shot, quality: .high, debugView: 0, elapsed: elapsed)
                bytes = combineLowHigh(low: lowBytes, high: highBytes, width: M37SnapshotCatalog.width3D, height: M37SnapshotCatalog.height3D)
            } else {
                let quality = qualityOverride ?? (shot.quality == "low" ? .low : .high)
                bytes = try renderer.render(shot: shot, quality: quality, debugView: shot.debugView, elapsed: elapsed)
            }
            // M29 HUD composite for the 18 M29 HUD shots and legacy punch/chase
            // close-ups; the new M30 punch shot also shows the hit HUD.
            let hudFocus: String?
            if shot.group == "m29HUD" {
                hudFocus = shot.focus
            } else if shot.focus == "punchHit" {
                hudFocus = "hudPunchHit"
            } else if shot.focus == "punchHitTarget" {
                hudFocus = "hudPunchHit"
            } else if shot.focus == "policeChaseDay" {
                hudFocus = "hudPoliceChaseDay"
            } else if shot.focus == "policeChaseNight" {
                hudFocus = "hudPoliceChaseNight"
            } else {
                hudFocus = nil
            }
            if let focus = hudFocus {
                bytes = M29HUDDraw.composite(
                    bytes: bytes, width: M37SnapshotCatalog.width3D, height: M37SnapshotCatalog.height3D,
                    state: M29HUDState.forFocus(focus)
                )
            }
            let stats = pictureStats(bytes)
            let blankThreshold = stats.pixels / 100
            if stats.alphaNonZero < stats.pixels / 2 || stats.rgbNonZero < blankThreshold || stats.meanRGB < 0.5 {
                print("M23Snapshots: blank or near-black picture \(shot.id): alpha>0 \(stats.alphaNonZero)/\(stats.pixels), rgb>0 \(stats.rgbNonZero)/\(stats.pixels), meanRGB \(stats.meanRGB), meanAlpha \(stats.meanAlpha)")
                exit(1)
            }
            if probe {
                print("M23Snapshots: probe stats alpha>0 \(stats.alphaNonZero)/\(stats.pixels), rgb>0 \(stats.rgbNonZero)/\(stats.pixels), meanRGB \(stats.meanRGB), meanAlpha \(stats.meanAlpha)")
                return
            }
            let url = outURL.appendingPathComponent(shot.id + ".png")
            try writePNG(bytes, width: M37SnapshotCatalog.width3D, height: M37SnapshotCatalog.height3D, to: url)
            manifest.append([
                "index": shot.index,
                "id": shot.id,
                "group": shot.group,
                "district": shot.district,
                "focus": shot.focus,
                "timeOfDay": shot.timeOfDay,
                "nightFactor": shot.nightFactor,
                "sunElevation": shot.sunElevation,
                "rain": shot.rain,
                "quality": shot.quality,
                "debugView": shot.debugView,
                "width": M37SnapshotCatalog.width3D,
                "height": M37SnapshotCatalog.height3D,
                "file": shot.id + ".png"
            ])
            done += 1
            if done % 12 == 0 || done == total {
                print("M23Snapshots: rendered \(done)/\(total)")
            }
        }
        // M30 UI shots: shared CoreGraphics UI at real phone point sizes.
        for uiShot in uiShots {
            let bytes = M30HUDDraw.renderUIShot(uiShot)
            let stats = pictureStats(bytes)
            let blankThreshold = stats.pixels / 100
            if stats.alphaNonZero < stats.pixels / 2 || stats.rgbNonZero < blankThreshold || stats.meanRGB < 0.5 {
                print("M23Snapshots: blank or near-black UI picture \(uiShot.id): meanRGB \(stats.meanRGB)")
                exit(1)
            }
            if probe {
                print("M23Snapshots: probe stats alpha>0 \(stats.alphaNonZero)/\(stats.pixels), rgb>0 \(stats.rgbNonZero)/\(stats.pixels), meanRGB \(stats.meanRGB), meanAlpha \(stats.meanAlpha)")
                return
            }
            let url = outURL.appendingPathComponent(uiShot.id + ".png")
            try writePNG(bytes, width: uiShot.pixelWidth, height: uiShot.pixelHeight, to: url)
            manifest.append([
                "index": uiShot.index,
                "id": uiShot.id,
                "group": uiShot.id.hasPrefix("m33_") ? "m33HUD" : "m30UI",
                "district": uiShot.id.hasPrefix("m33_") ? "M33HUD" : shotDistrict(for: uiShot),
                "focus": uiShot.focus,
                "logicalWidth": uiShot.logicalWidth,
                "logicalHeight": uiShot.logicalHeight,
                "width": uiShot.pixelWidth,
                "height": uiShot.pixelHeight,
                "file": uiShot.id + ".png"
            ])
            done += 1
            if done % 12 == 0 || done == total {
                print("M23Snapshots: rendered \(done)/\(total)")
            }
        }
        let manifestData = try JSONSerialization.data(withJSONObject: [
            "version": M37Version.marketing,
            "build": M37Version.build,
            "width": M37SnapshotCatalog.width3D,
            "height": M37SnapshotCatalog.height3D,
            "count": manifest.count,
            "shots": manifest
        ], options: [.prettyPrinted, .sortedKeys])
        try manifestData.write(to: outURL.appendingPathComponent("manifest.json"))
        print("M23Snapshots: wrote \(manifest.count) pictures to \(outURL.path)")
    } catch {
        print("M23Snapshots: failed: \(error.localizedDescription)")
        exit(1)
    }
}

private func shotDistrict(for shot: M30UIShot) -> String {
    shot.screen.name
}

main()
