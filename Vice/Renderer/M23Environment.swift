import Foundation
import Metal

/// M23 runtime sky environment capture. Renders the current sky into a
/// mipmapped cubemap once per frame, then the mesh shader uses it for
/// split-sum image-based lighting and the reflection kernels use it as the
/// sky fallback. No external HDR file or network access is needed.
final class M23EnvironmentCapture {
    let device: MTLDevice
    private let pipeline: MTLRenderPipelineState
    private(set) var cubemap: MTLTexture
    private(set) var quality: GraphicsQuality
    private(set) var mipCount: Int

    init(device: MTLDevice, library: MTLLibrary, quality: GraphicsQuality) throws {
        self.device = device
        self.quality = quality
        guard let vertex = library.makeFunction(name: "envCaptureVertex") else {
            throw RendererError.functionMissing("envCaptureVertex")
        }
        guard let fragment = library.makeFunction(name: "envCaptureFragment") else {
            throw RendererError.functionMissing("envCaptureFragment")
        }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "M23 Environment Capture"
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = .rgba16Float
        do {
            self.pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            throw RendererError.pipelineFailed("M23 Environment Capture: \(error.localizedDescription)")
        }
        guard let texture = M23EnvironmentCapture.makeCubemap(device: device, quality: quality) else {
            throw RendererError.targetAllocationFailed("M23 environment cubemap")
        }
        self.cubemap = texture
        self.mipCount = min(texture.mipmapLevelCount, M23LightingRules.environmentMipCount(for: quality))
    }

    private static func makeCubemap(device: MTLDevice, quality: GraphicsQuality) -> MTLTexture? {
        let size = M23LightingRules.environmentSize(for: quality)
        let descriptor = MTLTextureDescriptor.textureCubeDescriptor(
            pixelFormat: .rgba16Float, size: size, mipmapped: true
        )
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private
        let texture = device.makeTexture(descriptor: descriptor)
        texture?.label = "M23 Environment Cubemap \(size)"
        return texture
    }

    func updateQuality(_ newQuality: GraphicsQuality) {
        guard newQuality != quality else { return }
        quality = newQuality
        if let texture = M23EnvironmentCapture.makeCubemap(device: device, quality: newQuality) {
            cubemap = texture
            mipCount = min(texture.mipmapLevelCount, M23LightingRules.environmentMipCount(for: newQuality))
        }
    }

    /// Encodes six faces of the current sky and generates the mip chain.
    /// Call before the scene pass so the mesh shader can sample the result.
    @discardableResult
    func capture(commandBuffer: MTLCommandBuffer, frameUniforms: inout FrameUniforms) -> Bool {
        let size = cubemap.width
        guard size > 0 else { return false }
        var uniforms = frameUniforms
        for face in 0..<6 {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = cubemap
            pass.colorAttachments[0].slice = face
            pass.colorAttachments[0].level = 0
            pass.colorAttachments[0].loadAction = .clear
            pass.colorAttachments[0].storeAction = .store
            pass.colorAttachments[0].clearColor = MTLClearColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1.0)
            guard let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else {
                return false
            }
            encoder.label = "M23 Environment Face \(face)"
            encoder.setRenderPipelineState(pipeline)
            encoder.setViewport(MTLViewport(
                originX: 0.0, originY: 0.0,
                width: Double(size), height: Double(size),
                znear: 0.0, zfar: 1.0
            ))
            encoder.setFragmentBytes(&uniforms, length: MemoryLayout<FrameUniforms>.stride, index: 0)
            var faceIndex = UInt32(face)
            encoder.setFragmentBytes(&faceIndex, length: MemoryLayout<UInt32>.stride, index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }
        if cubemap.mipmapLevelCount > 1, let blit = commandBuffer.makeBlitCommandEncoder() {
            blit.label = "M23 Environment Mipmaps"
            blit.generateMipmaps(for: cubemap)
            blit.endEncoding()
        }
        return true
    }
}
