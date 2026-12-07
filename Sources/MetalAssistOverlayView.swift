import SwiftUI
import Metal
import MetalKit
import CoreVideo
import QuartzCore

final class MetalAssistRenderer: NSObject, MTKViewDelegate {
    private let device: MTLDevice?
    private let commandQueue: MTLCommandQueue?
    private var pipelineState: MTLRenderPipelineState?
    private var textureCache: CVMetalTextureCache?

    private let frameLock = NSLock()
    private var currentYRef: CVMetalTexture?
    private var currentCbCrRef: CVMetalTexture?
    private var yTexture: MTLTexture?
    private var cbcrTexture: MTLTexture?

    var zebraActive: Bool = true
    var zebraThreshold: Float = 0.94
    var peakingActive: Bool = false
    var peakingThreshold: Float = 0.16
    var loupeActive: Bool = false
    var targetPoint: CGPoint = CGPoint(x: 0.5, y: 0.5)

    private let startTime = CACurrentMediaTime()

    private static let mslSource = """
    #include <metal_stdlib>
    using namespace metal;

    struct VertexOut {
        float4 position [[position]];
        float2 uv;
    };

    vertex VertexOut assistVertex(uint vid [[vertex_id]]) {
        const float2 pos[4] = {
            float2(-1.0, -1.0),
            float2( 1.0, -1.0),
            float2(-1.0,  1.0),
            float2( 1.0,  1.0)
        };
        const float2 uvs[4] = {
            float2(0.0, 1.0),
            float2(1.0, 1.0),
            float2(0.0, 0.0),
            float2(1.0, 0.0)
        };
        VertexOut out;
        out.position = float4(pos[vid], 0.0, 1.0);
        out.uv = uvs[vid];
        return out;
    }

    inline float2 mapUV(float2 uv, float rotateLandscape) {
        if (rotateLandscape > 0.5) {
            return float2(uv.y, 1.0 - uv.x);
        }
        return uv;
    }

    inline float sampleLuma(texture2d<float, access::sample> yTex, sampler s, float2 uv, float rot) {
        return yTex.sample(s, clamp(mapUV(uv, rot), float2(0.001), float2(0.999))).r;
    }

    inline float3 sampleRGB(texture2d<float, access::sample> yTex,
                            texture2d<float, access::sample> cbcrTex,
                            sampler s,
                            float2 uv,
                            float rot) {
        float2 muv = clamp(mapUV(uv, rot), float2(0.001), float2(0.999));
        float y = yTex.sample(s, muv).r;
        float2 cbcr = cbcrTex.sample(s, muv).rg - float2(0.5, 0.5);
        float r = y + 1.402 * cbcr.y;
        float g = y - 0.344136 * cbcr.x - 0.714136 * cbcr.y;
        float b = y + 1.772 * cbcr.x;
        return clamp(float3(r, g, b), 0.0, 1.0);
    }

    inline float computeSobel(texture2d<float, access::sample> yTex,
                              sampler s,
                              float2 uv,
                              float2 stepUV,
                              float rot) {
        float tl = sampleLuma(yTex, s, uv + float2(-stepUV.x, -stepUV.y), rot);
        float tc = sampleLuma(yTex, s, uv + float2( 0.0,      -stepUV.y), rot);
        float tr = sampleLuma(yTex, s, uv + float2( stepUV.x, -stepUV.y), rot);
        float ml = sampleLuma(yTex, s, uv + float2(-stepUV.x,  0.0),      rot);
        float mr = sampleLuma(yTex, s, uv + float2( stepUV.x,  0.0),      rot);
        float bl = sampleLuma(yTex, s, uv + float2(-stepUV.x,  stepUV.y), rot);
        float bc = sampleLuma(yTex, s, uv + float2( 0.0,       stepUV.y), rot);
        float br = sampleLuma(yTex, s, uv + float2( stepUV.x,  stepUV.y), rot);

        float gx = -tl - 2.0 * ml - bl + tr + 2.0 * mr + br;
        float gy = -tl - 2.0 * tc - tr + bl + 2.0 * bc + br;
        return sqrt(gx * gx + gy * gy);
    }

    fragment float4 assistFragment(VertexOut in [[stage_in]],
                                   texture2d<float, access::sample> yTex [[texture(0)]],
                                   texture2d<float, access::sample> cbcrTex [[texture(1)]],
                                   constant float *p [[buffer(0)]]) {
        constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);

        float zebraOn      = p[0];
        float zebraThresh  = p[1];
        float peakOn       = p[2];
        float peakThresh   = p[3];
        float loupeOn      = p[4];
        float targetX      = p[5];
        float targetY      = p[6];
        float timeSec      = p[7];
        float rotLandscape = p[8];
        float stepX        = p[9];
        float stepY        = p[10];

        float2 stepUV = float2(stepX, stepY);

        // 1. 파란 세로 초점 롤러 조작 시 자동 점등되는 2.6x 광학 루페 (!Camera 옐로/오렌지 링)
        if (loupeOn > 0.5) {
            float2 loupeCenter = float2(clamp(targetX, 0.24, 0.76), clamp(targetY, 0.24, 0.76));
            float2 diff = in.uv - loupeCenter;
            diff.y *= (4.0 / 3.0);
            float dist = length(diff);
            float radius = 0.22;

            if (dist <= radius) {
                if (dist >= radius - 0.007) {
                    float3 ringCol = float3(0.94, 0.76, 0.25);
                    return float4(ringCol, 1.0);
                }
                float2 zoomedUV = float2(targetX, targetY) + (in.uv - loupeCenter) / 2.6;
                float3 rgb = sampleRGB(yTex, cbcrTex, s, zoomedUV, rotLandscape);

                float edgeInLoupe = computeSobel(yTex, s, zoomedUV, stepUV * 0.75, rotLandscape);
                float peakMask = smoothstep(peakThresh * 0.85, peakThresh * 0.85 + 0.14, edgeInLoupe);
                float3 peakColor = float3(0.95, 0.78, 0.22);
                float3 finalLoupe = mix(rgb, peakColor, peakMask * 0.90);

                if ((abs(diff.x) < 0.0018 && abs(diff.y) < 0.024) || (abs(diff.y) < 0.0018 && abs(diff.x) < 0.024)) {
                    finalLoupe = mix(finalLoupe, float3(0.96, 0.40, 0.18), 0.80);
                }
                return float4(finalLoupe, 1.0);
            }
        }

        float3 outColor = float3(0.0);
        float outAlpha = 0.0;

        // 2. 노출 오버 실시간 45도 지브라 패턴 (///)
        if (zebraOn > 0.5) {
            float luma = sampleLuma(yTex, s, in.uv, rotLandscape);
            if (luma >= zebraThresh) {
                float diag = fmod(fmod(in.position.x + in.position.y - timeSec * 28.0, 12.0) + 12.0, 12.0);
                if (diag < 6.0) {
                    outColor = float3(0.96, 0.40, 0.18);
                    outAlpha = 0.86;
                } else {
                    outColor = float3(0.06, 0.07, 0.05);
                    outAlpha = 0.72;
                }
            }
        }

        // 3. 실시간 Sobel 포커스 피킹 윤곽선
        if (peakOn > 0.5) {
            float edge = computeSobel(yTex, s, in.uv, stepUV, rotLandscape);
            if (edge > peakThresh) {
                float strength = smoothstep(peakThresh, peakThresh + 0.16, edge);
                float3 peakCol = float3(0.86, 1.0, 0.18);
                outColor = mix(outColor, peakCol, strength);
                outAlpha = max(outAlpha, strength * 0.92);
            }
        }

        return float4(outColor * outAlpha, outAlpha);
    }
    """

    override init() {
        let dev = MTLCreateSystemDefaultDevice()
        self.device = dev
        self.commandQueue = dev?.makeCommandQueue()
        super.init()

        guard let dev = dev else { return }
        _ = CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, dev, nil, &textureCache)

        do {
            let library = try dev.makeLibrary(source: Self.mslSource, options: nil)
            let desc = MTLRenderPipelineDescriptor()
            desc.vertexFunction = library.makeFunction(name: "assistVertex")
            desc.fragmentFunction = library.makeFunction(name: "assistFragment")
            if let att = desc.colorAttachments[0] {
                att.pixelFormat = .bgra8Unorm
                att.isBlendingEnabled = true
                att.rgbBlendOperation = .add
                att.alphaBlendOperation = .add
                att.sourceRGBBlendFactor = .one
                att.destinationRGBBlendFactor = .oneMinusSourceAlpha
                att.sourceAlphaBlendFactor = .one
                att.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            }
            self.pipelineState = try dev.makeRenderPipelineState(descriptor: desc)
        } catch {
            print("Metal pipeline build error: \(error)")
        }
    }

    func ingestSampleBuffer(_ pixelBuffer: CVPixelBuffer) {
        guard let cache = textureCache,
              CVPixelBufferGetPlaneCount(pixelBuffer) >= 2 else { return }

        let w0 = CVPixelBufferGetWidthOfPlane(pixelBuffer, 0)
        let h0 = CVPixelBufferGetHeightOfPlane(pixelBuffer, 0)
        let w1 = CVPixelBufferGetWidthOfPlane(pixelBuffer, 1)
        let h1 = CVPixelBufferGetHeightOfPlane(pixelBuffer, 1)

        var yRef: CVMetalTexture?
        var cbcrRef: CVMetalTexture?

        let s0 = CVMetalTextureCacheCreateTextureFromImage(
            kCFAllocatorDefault, cache, pixelBuffer, nil, .r8Unorm, w0, h0, 0, &yRef
        )
        let s1 = CVMetalTextureCacheCreateTextureFromImage(
            kCFAllocatorDefault, cache, pixelBuffer, nil, .rg8Unorm, w1, h1, 1, &cbcrRef
        )

        guard s0 == kCVReturnSuccess, s1 == kCVReturnSuccess,
              let validYRef = yRef, let validCbCrRef = cbcrRef,
              let yTex = CVMetalTextureGetTexture(validYRef),
              let cbcrTex = CVMetalTextureGetTexture(validCbCrRef) else { return }

        frameLock.lock()
        self.currentYRef = validYRef
        self.currentCbCrRef = validCbCrRef
        self.yTexture = yTex
        self.cbcrTexture = cbcrTex
        frameLock.unlock()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard let queue = commandQueue,
              let drawable = view.currentDrawable,
              let rpd = view.currentRenderPassDescriptor else { return }

        rpd.colorAttachments[0].loadAction = .clear
        rpd.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)

        guard let cmdBuf = queue.makeCommandBuffer(),
              let enc = cmdBuf.makeRenderCommandEncoder(descriptor: rpd) else { return }

        let anyActive = zebraActive || peakingActive || loupeActive
        frameLock.lock()
        let yTex = yTexture
        let cbcrTex = cbcrTexture
        frameLock.unlock()

        if anyActive, let pso = pipelineState, let yT = yTex, let cT = cbcrTex {
            let isLandscapeTex: Float = (yT.width > yT.height) ? 1.0 : 0.0
            let portraitW = Float(isLandscapeTex > 0.5 ? yT.height : yT.width)
            let portraitH = Float(isLandscapeTex > 0.5 ? yT.width : yT.height)

            let params: [Float] = [
                zebraActive ? 1.0 : 0.0,
                zebraThreshold,
                peakingActive ? 1.0 : 0.0,
                peakingThreshold,
                loupeActive ? 1.0 : 0.0,
                Float(targetPoint.x),
                Float(targetPoint.y),
                Float(CACurrentMediaTime() - startTime),
                isLandscapeTex,
                1.35 / max(240.0, portraitW),
                1.35 / max(320.0, portraitH)
            ]

            enc.setRenderPipelineState(pso)
            enc.setFragmentTexture(yT, index: 0)
            enc.setFragmentTexture(cT, index: 1)
            enc.setFragmentBytes(params, length: params.count * MemoryLayout<Float>.stride, index: 0)
            enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }

        enc.endEncoding()
        cmdBuf.present(drawable)
        cmdBuf.commit()
    }

    var metalDevice: MTLDevice? { device }
}

struct MetalAssistOverlayView: UIViewRepresentable {
    let renderer: MetalAssistRenderer
    let zebraActive: Bool
    let zebraThreshold: Float
    let peakingActive: Bool
    let peakingThreshold: Float
    let loupeActive: Bool
    let targetPoint: CGPoint

    func makeUIView(context: Context) -> MTKView {
        let mtk = MTKView(frame: .zero, device: renderer.metalDevice)
        mtk.isOpaque = false
        mtk.layer.isOpaque = false
        mtk.backgroundColor = .clear
        mtk.colorPixelFormat = .bgra8Unorm
        mtk.preferredFramesPerSecond = 60
        mtk.enableSetNeedsDisplay = false
        mtk.isPaused = false
        mtk.isUserInteractionEnabled = false
        mtk.delegate = renderer
        return mtk
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        renderer.zebraActive = zebraActive
        renderer.zebraThreshold = zebraThreshold
        renderer.peakingActive = peakingActive
        renderer.peakingThreshold = peakingThreshold
        renderer.loupeActive = loupeActive
        renderer.targetPoint = targetPoint
    }
}
