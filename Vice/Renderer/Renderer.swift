import Foundation
import Metal
import MetalKit
import os
import QuartzCore
import simd

enum RendererError: LocalizedError {
    case libraryUnavailable
    case commandQueueUnavailable
    case functionMissing(String)
    case pipelineFailed(String)
    case depthStateUnavailable
    case bufferAllocationFailed(String)

    var errorDescription: String? {
        switch self {
        case .libraryUnavailable:
            return "The compiled Metal shader library could not be loaded."
        case .commandQueueUnavailable:
            return "Metal could not create a command queue."
        case .functionMissing(let name):
            return "The shader function '\(name)' is missing."
        case .pipelineFailed(let detail):
            return "A render pipeline could not be created: \(detail)"
        case .depthStateUnavailable:
            return "Metal could not create a depth-stencil state."
        case .bufferAllocationFailed(let name):
            return "The \(name) buffer could not be allocated."
        }
    }
}

/// Keep this layout in lockstep with SceneUniforms in Shaders.metal (304 bytes):
/// 2 matrices + 11 float4 fields.
struct SceneUniforms {
    var viewProjection: simd_float4x4 = matrix_identity_float4x4
    var model: simd_float4x4 = matrix_identity_float4x4
    var cameraPosition: SIMD4<Float> = SIMD4<Float>(0, 2, 8, 1)
    var cameraRight: SIMD4<Float> = SIMD4<Float>(1, 0, 0, 0)
    var cameraUp: SIMD4<Float> = SIMD4<Float>(0, 1, 0, 0)
    var cameraForward: SIMD4<Float> = SIMD4<Float>(0, 0, -1, 0)
    var sunDirection: SIMD4<Float> = SIMD4<Float>(0, 0.16, -1, 0)
    var keyLightDirection: SIMD4<Float> = SIMD4<Float>(0, 1, 0, 0)
    var keyLightColor: SIMD4<Float> = SIMD4<Float>(3, 2, 1, 1)
    var rimLightColor: SIMD4<Float> = SIMD4<Float>(3, 1.5, 0.6, 1)
    var skyAmbient: SIMD4<Float> = SIMD4<Float>(0.2, 0.24, 0.4, 1)
    var groundAmbient: SIMD4<Float> = SIMD4<Float>(0.1, 0.055, 0.075, 1)
    var misc: SIMD4<Float> = SIMD4<Float>(0, 0.466, 1, 1)
}

/// First-pass Metal renderer:
///   1. Scene pass into an RGBA16F HDR target: analytic sky + lit PBR beacon.
///   2. Tone-map pass into the drawable: ACES + exposure, sRGB output.
/// Shadows, SSAO, bloom, and ray-traced reflections join this graph next.
final class Renderer {
    static let drawablePixelFormat: MTLPixelFormat = .bgra8Unorm_srgb

    private static let scenePixelFormat: MTLPixelFormat = .rgba16Float
    private static let depthPixelFormat: MTLPixelFormat = .depth32Float

    let device: MTLDevice
    let capabilities: DeviceCapabilities

    private let commandQueue: MTLCommandQueue
    private let skyPipeline: MTLRenderPipelineState
    private let meshPipeline: MTLRenderPipelineState
    private let toneMapPipeline: MTLRenderPipelineState
    private let skyDepthState: MTLDepthStencilState
    private let meshDepthState: MTLDepthStencilState
    private let vertexBuffer: MTLBuffer
    private let indexBuffer: MTLBuffer
    private let indexCount: Int

    private let scenePassDescriptor = MTLRenderPassDescriptor()
    private let startTime: CFTimeInterval
    private let logger = Logger(subsystem: "com.tyty97299.vice", category: "Renderer")

    private var sceneTexture: MTLTexture?
    private var depthTexture: MTLTexture?
    private var targetWidth = 0
    private var targetHeight = 0

    init(device: MTLDevice) throws {
        self.device = device
        self.capabilities = DeviceCapabilities(device: device)
        self.startTime = CACurrentMediaTime()

        guard let queue = device.makeCommandQueue() else {
            throw RendererError.commandQueueUnavailable
        }
        self.commandQueue = queue

        guard let library = device.makeDefaultLibrary() else {
            throw RendererError.libraryUnavailable
        }

        let sky = try Renderer.makePipeline(
            device: device,
            library: library,
            label: "Sky",
            vertexFunction: "skyVertex",
            fragmentFunction: "skyFragment",
            colorPixelFormat: Renderer.scenePixelFormat,
            depthPixelFormat: Renderer.depthPixelFormat
        )
        let mesh = try Renderer.makePipeline(
            device: device,
            library: library,
            label: "PBR Mesh",
            vertexFunction: "meshVertex",
            fragmentFunction: "meshFragment",
            colorPixelFormat: Renderer.scenePixelFormat,
            depthPixelFormat: Renderer.depthPixelFormat
        )
        let toneMap = try Renderer.makePipeline(
            device: device,
            library: library,
            label: "Tone Map",
            vertexFunction: "toneMapVertex",
            fragmentFunction: "toneMapFragment",
            colorPixelFormat: Renderer.drawablePixelFormat,
            depthPixelFormat: nil
        )
        self.skyPipeline = sky
        self.meshPipeline = mesh
        self.toneMapPipeline = toneMap

        let skyDepthDescriptor = MTLDepthStencilDescriptor()
        skyDepthDescriptor.label = "Sky Depth (no write)"
        skyDepthDescriptor.depthCompareFunction = .always
        skyDepthDescriptor.isDepthWriteEnabled = false
        guard let skyDepth = device.makeDepthStencilState(descriptor: skyDepthDescriptor) else {
            throw RendererError.depthStateUnavailable
        }
        self.skyDepthState = skyDepth

        let meshDepthDescriptor = MTLDepthStencilDescriptor()
        meshDepthDescriptor.label = "Mesh Depth (less, write)"
        meshDepthDescriptor.depthCompareFunction = .less
        meshDepthDescriptor.isDepthWriteEnabled = true
        guard let meshDepth = device.makeDepthStencilState(descriptor: meshDepthDescriptor) else {
            throw RendererError.depthStateUnavailable
        }
        self.meshDepthState = meshDepth

        let meshData = ProceduralMesh.artDecoBeacon()
        let vertexBufferLength = meshData.vertices.count * MemoryLayout<MeshVertex>.stride
        let indexBufferLength = meshData.indices.count * MemoryLayout<UInt16>.stride

        guard let vertexBuffer = meshData.vertices.withUnsafeBufferPointer({ buffer -> MTLBuffer? in
            guard let base = buffer.baseAddress else { return nil }
            return device.makeBuffer(
                bytes: UnsafeRawPointer(base),
                length: vertexBufferLength,
                options: .storageModeShared
            )
        }) else {
            throw RendererError.bufferAllocationFailed("vertex")
        }
        vertexBuffer.label = "Art Deco Beacon Vertices"
        self.vertexBuffer = vertexBuffer

        guard let indexBuffer = meshData.indices.withUnsafeBufferPointer({ buffer -> MTLBuffer? in
            guard let base = buffer.baseAddress else { return nil }
            return device.makeBuffer(
                bytes: UnsafeRawPointer(base),
                length: indexBufferLength,
                options: .storageModeShared
            )
        }) else {
            throw RendererError.bufferAllocationFailed("index")
        }
        indexBuffer.label = "Art Deco Beacon Indices"
        self.indexBuffer = indexBuffer
        self.indexCount = meshData.indices.count

        // Scene pass: clear once, store HDR colour, discard depth after use.
        scenePassDescriptor.colorAttachments[0].loadAction = .clear
        scenePassDescriptor.colorAttachments[0].storeAction = .store
        scenePassDescriptor.colorAttachments[0].clearColor = MTLClearColor(
            red: 0.012,
            green: 0.010,
            blue: 0.026,
            alpha: 1.0
        )
        scenePassDescriptor.depthAttachment.loadAction = .clear
        scenePassDescriptor.depthAttachment.storeAction = .dontCare
        scenePassDescriptor.depthAttachment.clearDepth = 1.0
    }

    private static func makePipeline(
        device: MTLDevice,
        library: MTLLibrary,
        label: String,
        vertexFunction: String,
        fragmentFunction: String,
        colorPixelFormat: MTLPixelFormat,
        depthPixelFormat: MTLPixelFormat?
    ) throws -> MTLRenderPipelineState {
        guard let vertex = library.makeFunction(name: vertexFunction) else {
            throw RendererError.functionMissing(vertexFunction)
        }
        guard let fragment = library.makeFunction(name: fragmentFunction) else {
            throw RendererError.functionMissing(fragmentFunction)
        }

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = label
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = colorPixelFormat
        if let depthPixelFormat = depthPixelFormat {
            descriptor.depthAttachmentPixelFormat = depthPixelFormat
        }

        do {
            return try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            throw RendererError.pipelineFailed("\(label): \(error.localizedDescription)")
        }
    }

    /// Renders one frame. Called from the MTKView delegate on the main thread.
    func draw(in view: MTKView) {
        guard let drawable = view.currentDrawable,
              let presentPass = view.currentRenderPassDescriptor else {
            return
        }

        let width = drawable.texture.width
        let height = drawable.texture.height
        guard width > 0, height > 0, updateTargetsIfNeeded(width: width, height: height) else {
            return
        }
        guard let sceneTexture = sceneTexture,
              let commandBuffer = commandQueue.makeCommandBuffer() else {
            return
        }

        let aspect = Float(width) / Float(max(height, 1))
        let elapsed = Float(CACurrentMediaTime() - startTime)
        var uniforms = makeUniforms(aspect: aspect, time: elapsed)
        let uniformLength = MemoryLayout<SceneUniforms>.stride

        // Pass 1: sky and mesh into the HDR scene target.
        guard let sceneEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: scenePassDescriptor) else {
            return
        }
        sceneEncoder.label = "Scene HDR"

        sceneEncoder.setDepthStencilState(skyDepthState)
        sceneEncoder.setRenderPipelineState(skyPipeline)
        sceneEncoder.setFragmentBytes(&uniforms, length: uniformLength, index: 0)
        sceneEncoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

        sceneEncoder.setDepthStencilState(meshDepthState)
        sceneEncoder.setRenderPipelineState(meshPipeline)
        sceneEncoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
        sceneEncoder.setVertexBytes(&uniforms, length: uniformLength, index: 1)
        sceneEncoder.setFragmentBytes(&uniforms, length: uniformLength, index: 0)
        sceneEncoder.drawIndexedPrimitives(
            type: .triangle,
            indexCount: indexCount,
            indexType: .uint16,
            indexBuffer: indexBuffer,
            indexBufferOffset: 0
        )
        sceneEncoder.endEncoding()

        // Pass 2: tone map the HDR scene into the sRGB drawable.
        guard let presentEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: presentPass) else {
            return
        }
        presentEncoder.label = "Tone Map"
        presentEncoder.setRenderPipelineState(toneMapPipeline)
        presentEncoder.setFragmentTexture(sceneTexture, index: 0)
        presentEncoder.setFragmentBytes(&uniforms, length: uniformLength, index: 0)
        presentEncoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        presentEncoder.endEncoding()

        commandBuffer.addCompletedHandler { [logger] completed in
            if let error = completed.error {
                logger.error("GPU command buffer failed: \(error.localizedDescription, privacy: .public)")
            }
        }
        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    private func updateTargetsIfNeeded(width: Int, height: Int) -> Bool {
        if width == targetWidth, height == targetHeight,
           sceneTexture != nil, depthTexture != nil {
            return true
        }

        let safeWidth = max(1, width)
        let safeHeight = max(1, height)

        let colorDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Renderer.scenePixelFormat,
            width: safeWidth,
            height: safeHeight,
            mipmapped: false
        )
        colorDescriptor.usage = [.renderTarget, .shaderRead]
        colorDescriptor.storageMode = .private

        let depthDescriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: Renderer.depthPixelFormat,
            width: safeWidth,
            height: safeHeight,
            mipmapped: false
        )
        depthDescriptor.usage = .renderTarget
        depthDescriptor.storageMode = .private

        guard let newSceneTexture = device.makeTexture(descriptor: colorDescriptor),
              let newDepthTexture = device.makeTexture(descriptor: depthDescriptor) else {
            logger.error("Could not allocate HDR or depth targets at \(safeWidth)x\(safeHeight).")
            return false
        }
        newSceneTexture.label = "Scene HDR RGBA16F"
        newDepthTexture.label = "Scene Depth32F"

        sceneTexture = newSceneTexture
        depthTexture = newDepthTexture
        targetWidth = safeWidth
        targetHeight = safeHeight

        scenePassDescriptor.colorAttachments[0].texture = newSceneTexture
        scenePassDescriptor.depthAttachment.texture = newDepthTexture
        return true
    }

    private func makeUniforms(aspect: Float, time: Float) -> SceneUniforms {
        // A slow orbit around the beacon. Landscape phones see a wide slice of
        // the sky, with the sun drifting through the frame as the camera moves.
        let orbit = 0.38 + time * 0.10
        let radius: Float = 8.8
        let eye = Float3(
            sinf(orbit) * radius,
            2.95 + 0.32 * sinf(time * 0.27),
            cosf(orbit) * radius
        )
        let target = Float3(0.0, 2.28, 0.0)
        let worldUp = Float3(0.0, 1.0, 0.0)

        let forward = simd_normalize(target - eye)
        let right = simd_normalize(simd_cross(forward, worldUp))
        let up = simd_cross(right, forward)

        let fovY: Float = 50.0 * Float.pi / 180.0
        let tanHalfFov = tanf(fovY * 0.5)
        let projection = makePerspective(
            fovYRadians: fovY,
            aspect: aspect,
            nearZ: 0.1,
            farZ: 120.0
        )
        let view = makeLookAt(eye: eye, target: target, up: worldUp)

        let sunDirection = simd_normalize(Float3(-0.45, 0.16, -0.88))
        let keyDirection = simd_normalize(Float3(-0.45, 0.62, 0.64))

        var uniforms = SceneUniforms()
        uniforms.viewProjection = projection * view
        uniforms.model = matrix_identity_float4x4
        uniforms.cameraPosition = SIMD4<Float>(eye.x, eye.y, eye.z, 1.0)
        uniforms.cameraRight = SIMD4<Float>(right.x, right.y, right.z, 0.0)
        uniforms.cameraUp = SIMD4<Float>(up.x, up.y, up.z, 0.0)
        uniforms.cameraForward = SIMD4<Float>(forward.x, forward.y, forward.z, 0.0)
        uniforms.sunDirection = SIMD4<Float>(sunDirection.x, sunDirection.y, sunDirection.z, 0.0)
        uniforms.keyLightDirection = SIMD4<Float>(keyDirection.x, keyDirection.y, keyDirection.z, 0.0)
        uniforms.keyLightColor = SIMD4<Float>(3.20, 1.85, 1.10, 1.0)
        uniforms.rimLightColor = SIMD4<Float>(3.80, 1.45, 0.62, 1.0)
        uniforms.skyAmbient = SIMD4<Float>(0.20, 0.24, 0.40, 1.0)
        uniforms.groundAmbient = SIMD4<Float>(0.10, 0.055, 0.075, 1.0)
        uniforms.misc = SIMD4<Float>(time, tanHalfFov, aspect, 1.0)
        return uniforms
    }
}
