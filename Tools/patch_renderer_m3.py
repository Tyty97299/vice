from pathlib import Path

p = Path('Vice/Renderer/Renderer.swift')
s = p.read_text()

def rep(old, new, count=1):
    global s
    if old not in s:
        raise SystemExit('MISSING:\n' + old[:500])
    s = s.replace(old, new, count)

# File-scope helper types.
rep('''private struct CameraState {
    let eye: Float3
    let target: Float3
    let forward: Float3
    let right: Float3
    let up: Float3
    let fovY: Float
}
''', '''private struct CameraState {
    let eye: Float3
    let target: Float3
    let forward: Float3
    let right: Float3
    let up: Float3
    let fovY: Float
}

private struct PrototypeMesh {
    let vertexBuffer: MTLBuffer
    let indexBuffer: MTLBuffer
    let indexCount: Int
}

private struct InstanceDraw {
    let prototype: Int
    let count: Int
    let buffer: MTLBuffer
}

/// Snapshot for the HUD, minimap and frame log.
struct WorldStats {
    let chunkCount: Int
    let totalChunks: Int
    let streamedBytes: Int
    let memoryBytes: UInt64
    let playerX: Float
    let playerY: Float
    let playerZ: Float
    let playerYaw: Float
    let stamina: Float
    let speed: Float
    let isSprinting: Bool
    let timeOfDay: Float
    let nightFactor: Float
    let clockText: String
}
''')

rep('''/// M2 renderer frame graph, in encoder order:
///   1. Shadow cascades (2 or 3 depth maps, texel snapped).
///   2. HDR scene pass: sky preset + PBR wet-street mesh + rain streaks.
''', '''/// M3 renderer frame graph, in encoder order:
///   1. Shadow cascades (2 or 3 depth maps, texel snapped), instanced city.
///   2. HDR scene pass: day/night sky + instanced city prototypes + player
///      humanoid + rain streaks.
''')

rep('''    private static let rainStreakCount = 720
''', '''    private static let rainStreakCount = 720
    static let farZ: Float = 450.0
''')

rep('''    private let shadowPipeline: MTLRenderPipelineState
    private let skyPipeline: MTLRenderPipelineState
    private let meshPipeline: MTLRenderPipelineState
''', '''    private let cityShadowPipeline: MTLRenderPipelineState
    private let skyPipeline: MTLRenderPipelineState
    private let cityPipeline: MTLRenderPipelineState
''')

rep('''    private let vertexBuffer: MTLBuffer
    private let indexBuffer: MTLBuffer
    private let indexCount: Int
    private let timestampRecorder: PassTimestampRecorder
''', '''    private let reflectionVertexBuffer: MTLBuffer?
    private let reflectionIndexBuffer: MTLBuffer?
    private let reflectionIndexCount: Int
    private var prototypeMeshes: [PrototypeMesh?] = []
    private var instanceBuffers: [MTLBuffer?] = []
    private let collisionWorld = CityCollisionWorld()
    private let cityStreamer = CityStreamer()
    private var playerState = PlayerController.startState()
    private var orbitYaw: Float = 0.0
    private var orbitPitch: Float = ThirdPersonCamera.defaultPitch
    private var cameraDistance: Float = ThirdPersonCamera.defaultDistance
    private var moveInput = SIMD2<Float>(0, 0)
    private var runHeld = false
    private var sprintHeld = false
    private var jumpRequested = false
    private var lastElapsed: Float = 0.0
    private let timestampRecorder: PassTimestampRecorder
''')

rep('''        let shadowPipeline = try Renderer.makeDepthOnlyPipeline(
            device: device, library: library, label: "Shadow Depth", vertexFunction: "shadowVertex"
        )''', '''        let shadowPipeline = try Renderer.makeDepthOnlyPipeline(
            device: device, library: library, label: "City Shadow Depth", vertexFunction: "cityShadowVertex"
        )''')

rep('''        let meshPipeline = try Renderer.makeRenderPipeline(
            device: device, library: library, label: "PBR Mesh",
            vertexFunction: "meshVertex", fragmentFunction: "meshFragment",
            colorPixelFormat: Renderer.scenePixelFormat, depthPixelFormat: Renderer.depthPixelFormat
        )''', '''        let meshPipeline = try Renderer.makeRenderPipeline(
            device: device, library: library, label: "City Instanced PBR",
            vertexFunction: "cityVertex", fragmentFunction: "meshFragment",
            colorPixelFormat: Renderer.scenePixelFormat, depthPixelFormat: Renderer.depthPixelFormat
        )''')

rep('''        self.shadowPipeline = shadowPipeline
        self.skyPipeline = skyPipeline
        self.meshPipeline = meshPipeline
''', '''        self.cityShadowPipeline = shadowPipeline
        self.skyPipeline = skyPipeline
        self.cityPipeline = meshPipeline
''')

rep('''        let mesh = ProceduralMesh.nightDriveScene()
        guard !mesh.vertices.isEmpty, !mesh.indices.isEmpty else {
            throw RendererError.geometryEmpty
        }
        let vertexLength = mesh.vertices.count * MemoryLayout<MeshVertex>.stride
        let indexLength = mesh.indices.count * MemoryLayout<UInt32>.stride
        guard let vertexBuffer = mesh.vertices.withUnsafeBufferPointer({ buffer -> MTLBuffer? in
            guard let base = buffer.baseAddress else { return nil }
            return device.makeBuffer(bytes: UnsafeRawPointer(base), length: vertexLength, options: .storageModeShared)
        }) else {
            throw RendererError.bufferAllocationFailed("vertex")
        }
        vertexBuffer.label = "M1 Showcase Vertices"
        guard let indexBuffer = mesh.indices.withUnsafeBufferPointer({ buffer -> MTLBuffer? in
            guard let base = buffer.baseAddress else { return nil }
            return device.makeBuffer(bytes: UnsafeRawPointer(base), length: indexLength, options: .storageModeShared)
        }) else {
            throw RendererError.bufferAllocationFailed("index")
        }
        indexBuffer.label = "M1 Showcase Indices"
        self.vertexBuffer = vertexBuffer
        self.indexBuffer = indexBuffer
        self.indexCount = mesh.indices.count
''', '''        // M3: shared instanced city prototypes. Missing or empty prototypes
        // are skipped at draw time, so empty chunks never trap.
        let prototypeData = ProceduralMesh.cityPrototypes()
        var builtPrototypes: [PrototypeMesh?] = []
        builtPrototypes.reserveCapacity(CityProto.prototypeCount)
        for index in 0..<CityProto.prototypeCount {
            let mesh = index < prototypeData.count
                ? prototypeData[index]
                : MeshData(vertices: [], indices: [])
            builtPrototypes.append(
                Renderer.makePrototypeMesh(device: device, mesh: mesh, label: "City Proto \\(index)")
            )
        }
        self.prototypeMeshes = builtPrototypes
        self.instanceBuffers = [MTLBuffer?](repeating: nil, count: CityProto.prototypeCount)

        // Static reflection proxy for the whole district; used only for the
        // ray-traced reflection acceleration structure built once below.
        let proxy = ProceduralMesh.cityReflectionProxy()
        let reflectionVertexBuffer = Renderer.makeBuffer(
            device: device, values: proxy.vertices, label: "Reflection Proxy Vertices"
        )
        let reflectionIndexBuffer = Renderer.makeBuffer(
            device: device, values: proxy.indices, label: "Reflection Proxy Indices"
        )
        self.reflectionVertexBuffer = reflectionVertexBuffer
        self.reflectionIndexBuffer = reflectionIndexBuffer
        self.reflectionIndexCount = proxy.indices.count
''')

rep('''        if capabilities.supportsRayTracing,
           let rtKernel = library.makeFunction(name: "reflectionRTKernel"),
           let rtPipeline = try? device.makeComputePipelineState(function: rtKernel) {
            self.reflectionRTPipeline = rtPipeline
            let accelerationStructure = Renderer.buildAccelerationStructure(
                device: device,
                commandQueue: queue,
                vertexBuffer: vertexBuffer,
                indexBuffer: indexBuffer,
                indexCount: mesh.indices.count
            )
            self.reflectionAccelerationStructure = accelerationStructure
            self.rayTracingReady = accelerationStructure != nil
        } else {
            self.rayTracingReady = false
        }
''', '''        if capabilities.supportsRayTracing,
           let rtKernel = library.makeFunction(name: "reflectionRTKernel"),
           let rtPipeline = try? device.makeComputePipelineState(function: rtKernel),
           let proxyVertexBuffer = reflectionVertexBuffer,
           let proxyIndexBuffer = reflectionIndexBuffer,
           reflectionIndexCount >= 3 {
            self.reflectionRTPipeline = rtPipeline
            let accelerationStructure = Renderer.buildAccelerationStructure(
                device: device,
                commandQueue: queue,
                vertexBuffer: proxyVertexBuffer,
                indexBuffer: proxyIndexBuffer,
                indexCount: reflectionIndexCount
            )
            self.reflectionAccelerationStructure = accelerationStructure
            self.rayTracingReady = accelerationStructure != nil
        } else {
            self.rayTracingReady = false
        }
''')

rep('''    private static func makeRenderPipeline(
''', '''    private static func makeBuffer<T>(device: MTLDevice, values: [T], label: String) -> MTLBuffer? {
        guard !values.isEmpty else { return nil }
        let length = values.count * MemoryLayout<T>.stride
        guard length > 0 else { return nil }
        return values.withUnsafeBufferPointer { buffer -> MTLBuffer? in
            guard let base = buffer.baseAddress else { return nil }
            guard let created = device.makeBuffer(
                bytes: UnsafeRawPointer(base),
                length: length,
                options: .storageModeShared
            ) else {
                return nil
            }
            created.label = label
            return created
        }
    }

    private static func makePrototypeMesh(device: MTLDevice, mesh: MeshData, label: String) -> PrototypeMesh? {
        guard mesh.vertices.count >= 3, mesh.indices.count >= 3, mesh.indices.count % 3 == 0 else {
            return nil
        }
        for index in mesh.indices where Int(index) >= mesh.vertices.count {
            return nil
        }
        guard let vertexBuffer = makeBuffer(device: device, values: mesh.vertices, label: "\\(label) Vertices"),
              let indexBuffer = makeBuffer(device: device, values: mesh.indices, label: "\\(label) Indices") else {
            return nil
        }
        return PrototypeMesh(vertexBuffer: vertexBuffer, indexBuffer: indexBuffer, indexCount: mesh.indices.count)
    }

    private static func makeRenderPipeline(
''')

# Player input + snapshot + draw building helpers before Draw.
rep('''    // MARK: - Draw

    func draw(in view: MTKView) {
''', '''    // MARK: - Player input and world snapshot

    func setMoveInput(_ vector: SIMD2<Float>) {
        moveInput = vector
    }

    func setRunHeld(_ held: Bool) {
        runHeld = held
    }

    func setSprintHeld(_ held: Bool) {
        sprintHeld = held
    }

    func requestJump() {
        jumpRequested = true
    }

    func addCameraOrbit(deltaX: Float, deltaY: Float) {
        guard deltaX.isFinite, deltaY.isFinite else { return }
        orbitYaw = PlayerController.wrapAngle(orbitYaw - deltaX * 0.0052)
        orbitPitch = min(
            max(orbitPitch - deltaY * 0.0040, ThirdPersonCamera.minPitch),
            ThirdPersonCamera.maxPitch
        )
    }

    func adjustCameraZoom(byScale scale: Float) {
        guard scale.isFinite, scale > 0.05 else { return }
        cameraDistance = ThirdPersonCamera.clampedDistance(cameraDistance / scale)
    }

    func resetInputs() {
        moveInput = SIMD2<Float>(0, 0)
        runHeld = false
        sprintHeld = false
        jumpRequested = false
    }

    func worldSnapshot() -> WorldStats {
        let streamBytes = cityStreamer.streamedBytes
        let gpuBytes = max(device.currentAllocatedSize, 0)
        let totalBytes = UInt64(gpuBytes) &+ UInt64(max(streamBytes, 0))
        let time = DayNightCycle.timeOfDay(at: lastElapsed)
        return WorldStats(
            chunkCount: cityStreamer.loadedCount,
            totalChunks: cityStreamer.totalChunkCount,
            streamedBytes: streamBytes,
            memoryBytes: totalBytes,
            playerX: playerState.position.x,
            playerY: playerState.position.y,
            playerZ: playerState.position.z,
            playerYaw: playerState.yaw,
            stamina: playerState.stamina,
            speed: playerState.speed,
            isSprinting: playerState.isSprinting,
            timeOfDay: time,
            nightFactor: DayNightCycle.nightFactor(atTime: time),
            clockText: DayNightCycle.clockText(at: lastElapsed)
        )
    }

    private func buildInstanceDraws() -> [InstanceDraw] {
        var grouped: [Int: [simd_float4x4]] = [:]
        for spec in cityStreamer.instances() {
            guard spec.prototype >= 0, spec.prototype < prototypeMeshes.count,
                  prototypeMeshes[spec.prototype] != nil else { continue }
            grouped[spec.prototype, default: []].append(spec.transform)
        }
        // Player humanoid: one extra instance of the shared player prototype.
        if CityProto.player >= 0, CityProto.player < prototypeMeshes.count,
           prototypeMeshes[CityProto.player] != nil {
            var bob: Float = 0.0
            if playerState.grounded && playerState.speed > 0.2 {
                bob = sinf(playerState.stridePhase) * 0.035
            }
            let position = SIMD3<Float>(
                playerState.position.x,
                playerState.position.y + bob,
                playerState.position.z
            )
            let playerMatrix = CityPlan.yawTransform(position: position, yaw: playerState.yaw)
            grouped[CityProto.player, default: []].append(playerMatrix)
        }
        var draws: [InstanceDraw] = []
        for proto in grouped.keys.sorted() {
            guard proto >= 0, proto < prototypeMeshes.count, proto < instanceBuffers.count,
                  prototypeMeshes[proto] != nil,
                  let matrices = grouped[proto], !matrices.isEmpty else { continue }
            let length = matrices.count * MemoryLayout<simd_float4x4>.stride
            guard length > 0 else { continue }
            var chosen: MTLBuffer?
            if let existing = instanceBuffers[proto], existing.length >= length {
                chosen = existing
            } else if let created = device.makeBuffer(length: length, options: .storageModeShared) {
                created.label = "City Instances \\(proto)"
                instanceBuffers[proto] = created
                chosen = created
            }
            guard let buffer = chosen else { continue }
            matrices.withUnsafeBufferPointer { pointer in
                guard let base = pointer.baseAddress else { return }
                buffer.contents().copyMemory(from: UnsafeRawPointer(base), byteCount: length)
            }
            draws.append(InstanceDraw(prototype: proto, count: matrices.count, buffer: buffer))
        }
        return draws
    }

    // MARK: - Draw

    func draw(in view: MTKView) {
''')

rep('''        frameCounter &+= 1
        let frameID = frameCounter

        let timestampSlot = timestampRecorder.acquire()
''', '''        frameCounter &+= 1
        let frameID = frameCounter
        lastElapsed = elapsed

        // M3 simulation: on-foot player, chunk streaming and frame instance list.
        let jumpNow = jumpRequested
        jumpRequested = false
        let playerInput = PlayerInput(move: moveInput, run: runHeld, sprint: sprintHeld, jump: jumpNow)
        playerState = PlayerController.update(
            state: playerState,
            input: playerInput,
            deltaTime: deltaTime,
            cameraYaw: orbitYaw,
            world: collisionWorld
        )
        cityStreamer.update(focus: SIMD2<Float>(playerState.position.x, playerState.position.z))
        let instanceDraws = buildInstanceDraws()

        let timestampSlot = timestampRecorder.acquire()
''')

rep('''        let sky = settings.sky.state
        let aspect = Float(outputWidth) / Float(max(outputHeight, 1))
        let camera = makeCamera(elapsed: elapsed)
        let viewMatrix = makeLookAt(eye: camera.eye, target: camera.target, up: Float3(0.0, 1.0, 0.0))
        let projectionMatrix = makePerspective(
            fovYRadians: camera.fovY,
            aspect: aspect,
            nearZ: 0.1,
            farZ: 220.0
        )
''', '''        let timeOfDay = DayNightCycle.timeOfDay(at: elapsed)
        let nightFactor = DayNightCycle.nightFactor(atTime: timeOfDay)
        let sky = settings.sky == .cycle ? DayNightCycle.state(atTime: timeOfDay) : settings.sky.state
        let aspect = Float(outputWidth) / Float(max(outputHeight, 1))
        let camera = makeCamera()
        let viewMatrix = makeLookAt(eye: camera.eye, target: camera.target, up: Float3(0.0, 1.0, 0.0))
        let projectionMatrix = makePerspective(
            fovYRadians: camera.fovY,
            aspect: aspect,
            nearZ: 0.1,
            farZ: Renderer.farZ
        )
''')

rep('''        frameUniforms.exposureParams = SIMD4<Float>(
            sky.exposureBias,
            edrHeadroom,
            outputPixelFormat == Renderer.edrPixelFormat ? 1.0 : 0.0,
            sky.exposureKey
        )
''', '''        frameUniforms.exposureParams = SIMD4<Float>(
            sky.exposureBias,
            edrHeadroom,
            outputPixelFormat == Renderer.edrPixelFormat ? 1.0 : 0.0,
            sky.exposureKey
        )
        frameUniforms.cycleParams = SIMD4<Float>(
            nightFactor,
            timeOfDay,
            DayNightCycle.sunElevation(atTime: timeOfDay),
            1.0 - nightFactor
        )
''')

rep('''            encoder.setRenderPipelineState(shadowPipeline)
            encoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
            encoder.setVertexBytes(&frameUniforms, length: uniformStride, index: 1)
            var cascadeIndexValue = UInt32(cascadeIndex)
            encoder.setVertexBytes(&cascadeIndexValue, length: MemoryLayout<UInt32>.stride, index: 2)
            encoder.drawIndexedPrimitives(
                type: .triangle,
                indexCount: indexCount,
                indexType: .uint32,
                indexBuffer: indexBuffer,
                indexBufferOffset: 0
            )
            encoder.endEncoding()
''', '''            encoder.setRenderPipelineState(cityShadowPipeline)
            encoder.setVertexBytes(&frameUniforms, length: uniformStride, index: 2)
            var cascadeIndexValue = UInt32(cascadeIndex)
            encoder.setVertexBytes(&cascadeIndexValue, length: MemoryLayout<UInt32>.stride, index: 3)
            for draw in instanceDraws {
                guard draw.prototype >= 0, draw.prototype < prototypeMeshes.count,
                      let mesh = prototypeMeshes[draw.prototype] else { continue }
                encoder.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
                encoder.setVertexBuffer(draw.buffer, offset: 0, index: 1)
                encoder.drawIndexedPrimitives(
                    type: .triangle,
                    indexCount: mesh.indexCount,
                    indexType: .uint32,
                    indexBuffer: mesh.indexBuffer,
                    indexBufferOffset: 0,
                    instanceCount: draw.count
                )
            }
            encoder.endEncoding()
''')

rep('''        sceneEncoder.setDepthStencilState(meshDepthState)
        sceneEncoder.setRenderPipelineState(meshPipeline)
        sceneEncoder.setVertexBuffer(vertexBuffer, offset: 0, index: 0)
        sceneEncoder.setVertexBytes(&frameUniforms, length: uniformStride, index: 1)
        sceneEncoder.setFragmentBytes(&frameUniforms, length: uniformStride, index: 0)
        let fallbackShadow = shadowTextures[cascadeCount - 1]
        for index in 0..<Renderer.maxCascades {
            let texture = index < cascadeCount ? shadowTextures[index] : fallbackShadow
            sceneEncoder.setFragmentTexture(texture, index: index)
        }
        sceneEncoder.drawIndexedPrimitives(
            type: .triangle,
            indexCount: indexCount,
            indexType: .uint32,
            indexBuffer: indexBuffer,
            indexBufferOffset: 0
        )
''', '''        sceneEncoder.setDepthStencilState(meshDepthState)
        sceneEncoder.setRenderPipelineState(cityPipeline)
        sceneEncoder.setVertexBytes(&frameUniforms, length: uniformStride, index: 2)
        sceneEncoder.setFragmentBytes(&frameUniforms, length: uniformStride, index: 0)
        let fallbackShadow = shadowTextures[cascadeCount - 1]
        for index in 0..<Renderer.maxCascades {
            let texture = index < cascadeCount ? shadowTextures[index] : fallbackShadow
            sceneEncoder.setFragmentTexture(texture, index: index)
        }
        for draw in instanceDraws {
            guard draw.prototype >= 0, draw.prototype < prototypeMeshes.count,
                  let mesh = prototypeMeshes[draw.prototype] else { continue }
            sceneEncoder.setVertexBuffer(mesh.vertexBuffer, offset: 0, index: 0)
            sceneEncoder.setVertexBuffer(draw.buffer, offset: 0, index: 1)
            sceneEncoder.drawIndexedPrimitives(
                type: .triangle,
                indexCount: mesh.indexCount,
                indexType: .uint32,
                indexBuffer: mesh.indexBuffer,
                indexBufferOffset: 0,
                instanceCount: draw.count
            )
        }
''')

rep('''        if reflectionBackend == .rayTraced,
           let rtPipeline = reflectionRTPipeline,
           let accelerationStructure = reflectionAccelerationStructure {
            traceEncoder.label = "Reflections RT"
            traceEncoder.setComputePipelineState(rtPipeline)
            traceEncoder.setAccelerationStructure(accelerationStructure, bufferIndex: 1)
            traceEncoder.setBuffer(vertexBuffer, offset: 0, index: 2)
            traceEncoder.setBuffer(indexBuffer, offset: 0, index: 3)
            traceEncoder.setBytes(&frameUniforms, length: uniformStride, index: 4)
''', '''        if reflectionBackend == .rayTraced,
           let rtPipeline = reflectionRTPipeline,
           let accelerationStructure = reflectionAccelerationStructure,
           let proxyVertexBuffer = reflectionVertexBuffer,
           let proxyIndexBuffer = reflectionIndexBuffer {
            traceEncoder.label = "Reflections RT"
            traceEncoder.setComputePipelineState(rtPipeline)
            traceEncoder.setAccelerationStructure(accelerationStructure, bufferIndex: 1)
            traceEncoder.setBuffer(proxyVertexBuffer, offset: 0, index: 2)
            traceEncoder.setBuffer(proxyIndexBuffer, offset: 0, index: 3)
            traceEncoder.setBytes(&frameUniforms, length: uniformStride, index: 4)
''')

rep('blurUniforms.params1 = SIMD4<Float>(0.1, 220.0, 2.5, 0.0)', 'blurUniforms.params1 = SIMD4<Float>(0.1, Renderer.farZ, 2.5, 0.0)')

rep('''    private func makeCamera(elapsed: Float) -> CameraState {
        // M2 Night Drive flythrough: glides down the art-deco street toward the ocean.
        let pose = NightDriveCamera.pose(at: elapsed)
        return CameraState(
            eye: pose.eye,
            target: pose.target,
            forward: pose.forward,
            right: pose.right,
            up: pose.up,
            fovY: pose.fovY
        )
    }
''', '''    private func makeCamera() -> CameraState {
        // M3: third-person camera behind the player's shoulder, orbit and zoom.
        let pose = ThirdPersonCamera.pose(
            playerPosition: playerState.position,
            yaw: orbitYaw,
            pitch: orbitPitch,
            distance: cameraDistance,
            world: collisionWorld
        )
        return CameraState(
            eye: pose.eye,
            target: pose.target,
            forward: pose.forward,
            right: pose.right,
            up: pose.up,
            fovY: pose.fovY
        )
    }
''')

# No direct old buffers or pipeline names should remain.
for leftover in ['meshPipeline', 'shadowPipeline)', 'vertexBuffer, offset: 0, index: 0)', 'indexBuffer: indexBuffer']:
    if leftover in s:
        print('NOTE leftover pattern:', leftover)
p.write_text(s)
print('Renderer patched; lines:', len(s.splitlines()))
