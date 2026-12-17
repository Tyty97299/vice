import AppKit
import Foundation
import Metal
import MetalKit
import simd

// M23 offscreen snapshot harness. Renders the 108-shot M23SnapshotCatalog with
// the real game shaders (sky, meshFragment, SSAO, env capture, ACES tone map)
// into 1280x720 PNGs. Run from the repo root:
//   /tmp/m23-snapshots --metallib /tmp/Shaders.metallib --out /tmp/m23-shots
// Add --probe to render only the first shot and exit.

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
    let assetsDir: URL
    let loader: MTKTextureLoader

    let sceneDirect: MTLTexture
    let sceneMask: MTLTexture
    let sceneIndirect: MTLTexture
    let depthTexture: MTLTexture
    let ssaoRaw: MTLTexture
    let ssaoBlur: MTLTexture
    let outputTexture: MTLTexture
    let readbackBuffer: MTLBuffer
    let dummyShadow: MTLTexture
    let dummyDetail: MTLTexture
    let dummyBloom: MTLTexture
    let dummyExposure: MTLTexture
    let dummyReflection: MTLTexture

    let skyPipeline: MTLRenderPipelineState
    let meshPipeline: MTLRenderPipelineState
    let skinnedPipeline: MTLRenderPipelineState
    let toneMapPipeline: MTLRenderPipelineState
    let ssaoPipeline: MTLComputePipelineState
    let ssaoBlurPipeline: MTLComputePipelineState
    let skyDepthState: MTLDepthStencilState
    let meshDepthState: MTLDepthStencilState
    let environment: M23EnvironmentCapture
    let textures: M23TextureSet
    let prototypeMeshes: [HarnessMesh?]
    let skinnedMeshes: [HarnessMesh?]

    init(device: MTLDevice, library: MTLLibrary, assetsDir: URL, width: Int, height: Int) throws {
        self.device = device
        self.library = library
        self.assetsDir = assetsDir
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
        self.ssaoRaw = try makeTarget(.r8Unorm, max(1, width / 2), max(1, height / 2), usage: [.shaderRead, .shaderWrite], storage: .private, label: "SSAO Raw")
        self.ssaoBlur = try makeTarget(.r8Unorm, max(1, width / 2), max(1, height / 2), usage: [.shaderRead, .shaderWrite], storage: .private, label: "SSAO Blur")
        self.outputTexture = try makeTarget(.rgba8Unorm_srgb, width, height, usage: [.renderTarget, .shaderRead], storage: .private, label: "Snapshot Output")
        guard let readback = device.makeBuffer(length: width * height * 4, options: .storageModeShared) else {
            throw RendererError.targetAllocationFailed("readback buffer")
        }
        self.readbackBuffer = readback

        func makeDummy(_ format: MTLPixelFormat, bytes: [UInt8], label: String) throws -> MTLTexture {
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: 1, height: 1, mipmapped: false)
            desc.usage = [.shaderRead]
            desc.storageMode = .shared
            guard let tex = device.makeTexture(descriptor: desc) else {
                throw RendererError.targetAllocationFailed(label)
            }
            var copy = bytes
            let rowBytes: Int
            switch format {
            case .depth32Float: rowBytes = 4
            case .rgba16Float: rowBytes = 8
            case .r8Unorm: rowBytes = 1
            default: rowBytes = 4
            }
            tex.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &copy, bytesPerRow: rowBytes)
            tex.label = label
            return tex
        }
        func makeDummyDepth(_ format: MTLPixelFormat, label: String) throws -> MTLTexture {
            // Depth textures cannot use shared or managed storage on Apple and
            // paravirtual Metal devices, so clear the dummy map in a tiny private pass.
            let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: 1, height: 1, mipmapped: false)
            desc.usage = [.shaderRead, .renderTarget]
            desc.storageMode = .private
            guard let tex = device.makeTexture(descriptor: desc) else {
                throw RendererError.targetAllocationFailed(label)
            }
            tex.label = label
            guard let cb = queue.makeCommandBuffer() else {
                throw RendererError.targetAllocationFailed("Dummy Shadow command buffer")
            }
            let pass = MTLRenderPassDescriptor()
            pass.depthAttachment.texture = tex
            pass.depthAttachment.loadAction = .clear
            pass.depthAttachment.storeAction = .store
            pass.depthAttachment.clearDepth = 1.0
            guard let enc = cb.makeRenderCommandEncoder(descriptor: pass) else {
                throw RendererError.targetAllocationFailed("Dummy Shadow encoder")
            }
            enc.endEncoding()
            cb.commit()
            cb.waitUntilCompleted()
            if let error = cb.error {
                throw RendererError.pipelineFailed("Dummy Shadow clear: \(error.localizedDescription)")
            }
            return tex
        }
        self.dummyShadow = try makeDummyDepth(.depth32Float, label: "Dummy Shadow")
        self.dummyDetail = try makeDummy(.rgba8Unorm, bytes: [128, 128, 255, 255], label: "Dummy Detail")
        self.dummyBloom = try makeDummy(.rgba16Float, bytes: [0, 0, 0, 0, 0, 0, 0, 0], label: "Dummy Bloom")
        self.dummyExposure = try makeDummy(.rgba16Float, bytes: [0x00, 0x3C, 0x00, 0x00, 0, 0, 0, 0], label: "Dummy Exposure")
        self.dummyReflection = try makeDummy(.rgba16Float, bytes: [0, 0, 0, 0, 0, 0, 0, 0], label: "Dummy Reflection")

        func makeRenderPipeline(_ label: String, _ vertex: String, _ fragment: String, color: MTLPixelFormat, depth: MTLPixelFormat?, mask: MTLPixelFormat?, indirect: MTLPixelFormat?) throws -> MTLRenderPipelineState {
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
            do {
                return try device.makeRenderPipelineState(descriptor: desc)
            } catch {
                throw RendererError.pipelineFailed("\(label): \(error.localizedDescription)")
            }
        }

        self.skyPipeline = try makeRenderPipeline("M23 Sky", "skyVertex", "skyFragment", color: .rgba16Float, depth: .depth32Float, mask: .r8Unorm, indirect: .rgba16Float)
        self.meshPipeline = try makeRenderPipeline("M23 Mesh", "cityVertex", "meshFragment", color: .rgba16Float, depth: .depth32Float, mask: .r8Unorm, indirect: .rgba16Float)
        self.skinnedPipeline = try makeRenderPipeline("M23 Skinned", "skinnedVertex", "meshFragment", color: .rgba16Float, depth: .depth32Float, mask: .r8Unorm, indirect: .rgba16Float)
        self.toneMapPipeline = try makeRenderPipeline("M23 Tone Map", "toneMapVertex", "toneMapFragment", color: .rgba8Unorm_srgb, depth: nil, mask: nil, indirect: nil)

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
        self.skyDepthState = try makeDepthState("M23 Sky Depth", compare: .always, write: false)
        self.meshDepthState = try makeDepthState("M23 Mesh Depth", compare: .less, write: true)
        self.environment = try M23EnvironmentCapture(device: device, library: library, quality: .high)

        func loadTexture(_ name: String, _ kind: M23AssetKind) throws -> MTLTexture {
            let url = assetsDir.appendingPathComponent(name + ".png")
            guard FileManager.default.fileExists(atPath: url.path) else {
                throw RendererError.targetAllocationFailed("missing source PNG \(name)")
            }
            let options = M23TextureLibrary.options(srgb: M23TextureRules.isSRGB(kind), generateMipmaps: true)
            do {
                return try textureLoader.newTexture(URL: url, options: options)
            } catch {
                throw RendererError.targetAllocationFailed("texture \(name): \(error.localizedDescription)")
            }
        }
        self.textures = M23TextureSet(
            worldAlbedo: try loadTexture(M23AssetCatalog.worldAtlasName(for: .high), .worldAlbedo),
            worldNormal: try loadTexture(M23AssetCatalog.worldNormalAssetName(for: .high), .worldNormal),
            worldORM: try loadTexture(M23AssetCatalog.worldORMAssetName(for: .high), .worldORM),
            roadORM: try loadTexture(M23AssetCatalog.roadORMAssetName(for: .high), .roadORM),
            sidewalkORM: try loadTexture(M23AssetCatalog.sidewalkORMAssetName(for: .high), .sidewalkORM),
            carPaintORM: try loadTexture(M23AssetCatalog.carPaintORMName, .carPaintORM),
            propsNormal: try loadTexture(M23AssetCatalog.propsNormalAssetName(for: .high), .propsNormal),
            propsORM: try loadTexture(M23AssetCatalog.propsORMAssetName(for: .high), .propsORM),
            characterAlbedo: try loadTexture(M23AssetCatalog.characterAlbedoName, .characterAlbedo),
            characterNormal: try loadTexture(M23AssetCatalog.characterNormalName, .characterNormal),
            characterORM: try loadTexture(M23AssetCatalog.characterORMName, .characterORM),
            atlasORM: try loadTexture(M23AssetCatalog.atlasORMAssetName(for: .high), .atlasORM)
        )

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

    func render(shot: M23SnapshotShot, elapsed: Float) throws -> [UInt8] {
        let aspect = Float(width) / Float(max(height, 1))
        let eye = shot.camera
        let target = shot.target
        let forward = simd_normalize(target - eye)
        let right = simd_normalize(simd_cross(forward, SIMD3<Float>(0, 1, 0)))
        let up = simd_cross(right, forward)
        let view = makeLookAt(eye: eye, target: target, up: SIMD3<Float>(0, 1, 0))
        let projection = makePerspective(fovYRadians: shot.fovDegrees * Float.pi / 180.0, aspect: aspect, nearZ: 0.1, farZ: 900.0)
        let viewProjection = projection * view
        let invViewProjection = simd_inverse(viewProjection)
        let invProjection = simd_inverse(projection)

        let sky = DayNightCycle.state(atTime: shot.timeOfDay)
        let keyDirection = simd_normalize(sky.keyDirection)
        let sunDirection = simd_normalize(sky.sunDirection)
        let m23Light = M23LightingRules.lighting(
            timeOfDay: shot.timeOfDay, nightFactor: shot.nightFactor,
            sunElevation: shot.sunElevation, rain: shot.rain, quality: .high
        )

        var frame = FrameUniforms()
        frame.viewProjection = viewProjection
        frame.view = view
        frame.projection = projection
        frame.invViewProjection = invViewProjection
        frame.invProjection = invProjection
        frame.model = matrix_identity_float4x4
        frame.lightViewProjection0 = matrix_identity_float4x4
        frame.lightViewProjection1 = matrix_identity_float4x4
        frame.lightViewProjection2 = matrix_identity_float4x4
        frame.cameraPosition = SIMD4<Float>(eye.x, eye.y, eye.z, 1.0)
        frame.cameraRight = SIMD4<Float>(right.x, right.y, right.z, 0.0)
        frame.cameraUp = SIMD4<Float>(up.x, up.y, up.z, 0.0)
        frame.cameraForward = SIMD4<Float>(forward.x, forward.y, forward.z, 0.0)
        frame.sunDirection = SIMD4<Float>(sunDirection.x, sunDirection.y, sunDirection.z, 0.0)
        frame.keyLightDirection = SIMD4<Float>(keyDirection.x, keyDirection.y, keyDirection.z, 0.0)
        frame.keyLightColor = SIMD4<Float>(sky.keyColor, 1.0)
        frame.rimLightColor = SIMD4<Float>(sky.rimColor, 1.0)
        frame.skyAmbient = SIMD4<Float>(sky.skyAmbient, 1.0)
        frame.groundAmbient = SIMD4<Float>(sky.groundAmbient, 1.0)
        frame.misc = SIMD4<Float>(elapsed, tanf(shot.fovDegrees * Float.pi / 360.0), aspect, 1.0 / 60.0)
        frame.fogColor = SIMD4<Float>(m23Light.fogColor, m23Light.fogDensity)
        frame.fogParams = SIMD4<Float>(sky.fogHeightFalloff, 0.0, 0.0, M23LightingRules.ssaoIndirectStrength)
        frame.skyHorizonColor = SIMD4<Float>(sky.horizonColor, 1.0)
        frame.skyMiddleColor = SIMD4<Float>(sky.middleColor, 1.0)
        frame.skyZenithColor = SIMD4<Float>(sky.zenithColor, 1.0)
        frame.sunLowColor = SIMD4<Float>(sky.sunLowColor, 1.0)
        frame.sunHighColor = SIMD4<Float>(sky.sunHighColor, 1.0)
        frame.oceanNearColor = SIMD4<Float>(sky.oceanNearColor, 1.0)
        frame.oceanFarColor = SIMD4<Float>(sky.oceanFarColor, 1.0)
        frame.hazeColor = SIMD4<Float>(sky.hazeColor, 1.0)
        frame.skyParams = SIMD4<Float>(sky.sunRadius, sky.starIntensity, sky.sunIntensity, 1.0)
        frame.cascadeSplits = SIMD4<Float>(5, 15, 60, 3)
        frame.cascadeTexelSizes = SIMD4<Float>(1.0 / 2048.0, 1.0 / 1536.0, 1.0 / 1024.0, 0)
        frame.shadowParams = SIMD4<Float>(0.00035, 1.6, 1.0, 0)
        frame.bloomParams = SIMD4<Float>(m23Light.bloomIntensity, m23Light.bloomThreshold, 0, 0)
        frame.exposureParams = SIMD4<Float>(sky.exposureBias, 1.0, 0.0, sky.exposureKey)
        frame.cycleParams = SIMD4<Float>(shot.nightFactor, shot.timeOfDay, shot.sunElevation, 1.0 - shot.nightFactor)
        frame.weatherParams = SIMD4<Float>(shot.rain, shot.rain * 0.85, shot.rain * 0.5, 0.0)
        frame.postParams = SIMD4<Float>(0.0, 0.0, 0.22, 1.0)

        var m23 = M23Uniforms()
        m23.envParams = SIMD4<Float>(m23Light.environmentIntensity, Float(environment.mipCount), M23LightingRules.environmentRotation, 1.0)
        m23.materialParams = SIMD4<Float>(Float(M23MaterialRules.worldAtlasColumns), Float(M23MaterialRules.worldAtlasRows), M23MaterialRules.worldAtlasScale, Float(M23MaterialRules.characterAtlasColumns))
        m23.pbrParams = SIMD4<Float>(M23MaterialRules.roadNormalStrength, M23MaterialRules.sidewalkNormalStrength, M23MaterialRules.propsNormalStrength, M23MaterialRules.characterNormalStrength)
        m23.contactParams = SIMD4<Float>(m23Light.contactShadowStrength, M23LightingRules.contactShadowRadius, M23LightingRules.contactShadowHeight, M23LightingRules.ssaoIndirectStrength)

        guard let commandBuffer = queue.makeCommandBuffer() else {
            throw RendererError.targetAllocationFailed("command buffer")
        }
        environment.capture(commandBuffer: commandBuffer, frameUniforms: &frame)

        // SSAO + blur.
        let halfW = ssaoRaw.width
        let halfH = ssaoRaw.height
        if let enc = commandBuffer.makeComputeCommandEncoder() {
            enc.label = "M23 SSAO"
            enc.setComputePipelineState(ssaoPipeline)
            enc.setTexture(depthTexture, index: 0)
            enc.setTexture(ssaoRaw, index: 1)
            var u = SSAOUniforms()
            u.view = view
            u.projection = projection
            u.invProjection = invProjection
            u.params0 = SIMD4<Float>(M23LightingRules.ssaoRadius, M23LightingRules.ssaoBias, M23LightingRules.ssaoIntensity, Float(M23LightingRules.ssaoSamples(for: .high)))
            u.params1 = SIMD4<Float>(Float(width), Float(height), Float(halfW), Float(halfH))
            enc.setBytes(&u, length: MemoryLayout<SSAOUniforms>.stride, index: 0)
            enc.dispatchThreadgroups(MTLSize(width: (halfW + 7) / 8, height: (halfH + 7) / 8, depth: 1), threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
            enc.endEncoding()
        }
        if let enc = commandBuffer.makeComputeCommandEncoder() {
            enc.label = "M23 SSAO Blur"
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

        // Group city instances around the shot target.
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
        // Guarantee cars in every shot.
        for i in 0..<4 {
            let angle = Float(i) * 1.5708 + Float(shot.index) * 0.37
            let pos = SIMD3<Float>(target.x + cosf(angle) * 7.5, CityPlan.blockGroundY, target.z + sinf(angle) * 7.5)
            let proto = CityProto.car(kindIndex: i % CityProto.carCount)
            grouped[proto, default: []].append(CityPlan.yawTransform(position: pos, yaw: angle + 1.5708))
        }

        // Scene pass.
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

        guard let scene = commandBuffer.makeRenderCommandEncoder(descriptor: scenePass) else {
            throw RendererError.targetAllocationFailed("scene encoder")
        }
        scene.label = "M23 Scene"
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
        for i in 0..<3 { scene.setFragmentTexture(dummyShadow, index: i) }
        scene.setFragmentTexture(dummyDetail, index: 3)
        scene.setFragmentTexture(textures.worldAlbedo, index: 4)
        scene.setFragmentTexture(textures.worldAlbedo, index: 5)
        scene.setFragmentTexture(textures.worldNormal, index: 6)
        scene.setFragmentTexture(textures.worldAlbedo, index: 7)
        scene.setFragmentTexture(textures.worldNormal, index: 8)
        scene.setFragmentTexture(textures.worldNormal, index: 9)
        scene.setFragmentTexture(textures.worldAlbedo, index: 10)
        scene.setFragmentTexture(textures.worldNormal, index: 11)
        scene.setFragmentTexture(textures.worldAlbedo, index: 12)
        scene.setFragmentTexture(environment.cubemap, index: 13)
        scene.setFragmentTexture(textures.worldAlbedo, index: 14)
        scene.setFragmentTexture(textures.worldNormal, index: 15)
        scene.setFragmentTexture(textures.worldORM, index: 16)
        scene.setFragmentTexture(textures.roadORM, index: 17)
        scene.setFragmentTexture(textures.sidewalkORM, index: 18)
        scene.setFragmentTexture(textures.carPaintORM, index: 19)
        scene.setFragmentTexture(textures.propsNormal, index: 20)
        scene.setFragmentTexture(textures.propsORM, index: 21)
        scene.setFragmentTexture(textures.characterAlbedo, index: 22)
        scene.setFragmentTexture(textures.characterNormal, index: 23)
        scene.setFragmentTexture(textures.characterORM, index: 24)
        scene.setFragmentTexture(textures.atlasORM, index: 25)

        for (proto, matrices) in grouped {
            guard proto >= 0, proto < prototypeMeshes.count, let mesh = prototypeMeshes[proto] else { continue }
            guard let buffer = device.makeBuffer(bytes: matrices, length: MemoryLayout<simd_float4x4>.stride * matrices.count, options: .storageModeShared) else { continue }
            scene.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
            scene.setVertexBuffer(buffer, offset: 0, index: 1)
            scene.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indexCount, indexType: .uint32, indexBuffer: mesh.indexBuffer, indexBufferOffset: 0, instanceCount: matrices.count)
        }

        // Skinned crowd: six pedestrians around the target.
        let pedCount = min(6, skinnedMeshes.count)
        if pedCount > 0 {
            var palettes: [simd_float4x4] = []
            var tints: [SIMD4<Float>] = []
            for i in 0..<pedCount {
                let angle = Float(i) * 1.047 + Float(shot.index) * 0.21
                let pos = SIMD3<Float>(target.x + cosf(angle) * 3.4, CityPlan.blockGroundY, target.z + sinf(angle) * 3.4)
                let base = simd_float4x4(columns: (
                    SIMD4<Float>(1, 0, 0, 0),
                    SIMD4<Float>(0, 1, 0, 0),
                    SIMD4<Float>(0, 0, 1, 0),
                    SIMD4<Float>(pos.x, pos.y, pos.z, 1)
                ))
                for _ in 0..<16 { palettes.append(base) }
                tints.append(SIMD4<Float>(1.0, 0.92 + 0.02 * Float(i), 0.86 + 0.02 * Float(i), 1.0))
            }
            if let paletteBuffer = device.makeBuffer(bytes: palettes, length: MemoryLayout<simd_float4x4>.stride * palettes.count, options: .storageModeShared),
               let tintBuffer = device.makeBuffer(bytes: tints, length: MemoryLayout<SIMD4<Float>>.stride * tints.count, options: .storageModeShared) {
                scene.setRenderPipelineState(skinnedPipeline)
                scene.setVertexBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 2)
                scene.setVertexBuffer(paletteBuffer, offset: 0, index: 1)
                scene.setVertexBuffer(tintBuffer, offset: 0, index: 3)
                for i in 0..<pedCount {
                    guard let mesh = skinnedMeshes[i] else { continue }
                    scene.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
                    scene.drawIndexedPrimitives(type: .triangle, indexCount: mesh.indexCount, indexType: .uint32, indexBuffer: mesh.indexBuffer, indexBufferOffset: 0, instanceCount: 1, baseVertex: 0, baseInstance: i)
                }
            }
        }
        scene.endEncoding()

        // Tone map to the shared output texture.
        let present = MTLRenderPassDescriptor()
        present.colorAttachments[0].texture = outputTexture
        present.colorAttachments[0].loadAction = .clear
        present.colorAttachments[0].storeAction = .store
        present.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        guard let tone = commandBuffer.makeRenderCommandEncoder(descriptor: present) else {
            throw RendererError.targetAllocationFailed("tone encoder")
        }
        tone.label = "M23 Tone Map"
        tone.setRenderPipelineState(toneMapPipeline)
        tone.setFragmentBytes(&frame, length: MemoryLayout<FrameUniforms>.stride, index: 0)
        tone.setFragmentTexture(sceneDirect, index: 0)
        tone.setFragmentTexture(ssaoBlur, index: 1)
        tone.setFragmentTexture(dummyBloom, index: 2)
        tone.setFragmentTexture(dummyExposure, index: 3)
        tone.setFragmentTexture(dummyReflection, index: 4)
        tone.setFragmentTexture(depthTexture, index: 5)
        tone.setFragmentTexture(sceneMask, index: 6)
        tone.setFragmentTexture(sceneIndirect, index: 7)
        tone.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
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

func main() {
    var metallibPath = "/tmp/Shaders.metallib"
    var outDir = "/tmp/m23-shots"
    var probe = false
    var limit = M23SnapshotCatalog.shotCount
    var args = CommandLine.arguments.dropFirst()
    while let arg = args.popFirst() {
        switch arg {
        case "--metallib": if let v = args.popFirst() { metallibPath = v }
        case "--out": if let v = args.popFirst() { outDir = v }
        case "--probe": probe = true
        case "--limit": if let v = args.popFirst(), let n = Int(v) { limit = n }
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
    let assetsDir = root.appendingPathComponent("Vice/M23Assets/source")
    let outURL = URL(fileURLWithPath: outDir)
    do {
        try FileManager.default.createDirectory(at: outURL, withIntermediateDirectories: true)
        let renderer = try M23SnapshotRenderer(
            device: device, library: library, assetsDir: assetsDir,
            width: M23SnapshotCatalog.width, height: M23SnapshotCatalog.height
        )
        let shots = Array(M23SnapshotCatalog.allShots.prefix(max(1, min(limit, M23SnapshotCatalog.shotCount))))
        var manifest: [[String: Any]] = []
        for (index, shot) in shots.enumerated() {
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
            let url = outURL.appendingPathComponent(shot.id + ".png")
            try writePNG(bytes, width: M23SnapshotCatalog.width, height: M23SnapshotCatalog.height, to: url)
            manifest.append([
                "index": shot.index,
                "id": shot.id,
                "district": shot.district,
                "focus": shot.focus,
                "timeOfDay": shot.timeOfDay,
                "nightFactor": shot.nightFactor,
                "sunElevation": shot.sunElevation,
                "rain": shot.rain,
                "file": shot.id + ".png"
            ])
            if probe {
                print("M23Snapshots: probe rendered \(shot.id) -> \(url.path)")
                return
            }
            if (index + 1) % 12 == 0 || index + 1 == shots.count {
                print("M23Snapshots: rendered \(index + 1)/\(shots.count)")
            }
        }
        let manifestData = try JSONSerialization.data(withJSONObject: [
            "version": M23Version.marketing,
            "build": M23Version.build,
            "width": M23SnapshotCatalog.width,
            "height": M23SnapshotCatalog.height,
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

main()
