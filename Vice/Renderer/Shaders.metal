#include <metal_stdlib>
#include <metal_raytracing>
#include <metal_atomic>
using namespace metal;
using namespace raytracing;

// Keep every struct below in lockstep with Vice/Core/RenderTypes.swift.
// M1SelfTest checks the Swift strides: Frame 1056, SSAO 240, Blur 48,
// Bloom 32, Exposure 32, Reflection 384.

struct FrameUniforms {
    float4x4 viewProjection;
    float4x4 view;
    float4x4 projection;
    float4x4 invViewProjection;
    float4x4 invProjection;
    float4x4 model;
    float4x4 lightViewProjection0;
    float4x4 lightViewProjection1;
    float4x4 lightViewProjection2;
    float4 cameraPosition;
    float4 cameraRight;
    float4 cameraUp;
    float4 cameraForward;
    float4 sunDirection;
    float4 keyLightDirection;
    float4 keyLightColor;
    float4 rimLightColor;
    float4 skyAmbient;
    float4 groundAmbient;
    float4 misc;            // x time, y tanHalfFov, z aspect, w frame dt
    float4 fogColor;        // rgb fog colour, a density
    float4 fogParams;       // x height falloff, y unused, z debug view, w SSAO strength
    float4 skyHorizonColor;
    float4 skyMiddleColor;
    float4 skyZenithColor;
    float4 sunLowColor;
    float4 sunHighColor;
    float4 oceanNearColor;
    float4 oceanFarColor;
    float4 hazeColor;
    float4 skyParams;       // x sun radius, y star intensity, z sun intensity, w unused
    float4 cascadeSplits;   // x,y,z far distance per cascade, w cascade count
    float4 cascadeTexelSizes; // x,y,z 1/resolution, w unused
    float4 shadowParams;    // x depth bias, y normal bias scale, z PCF radius, w unused
    float4 bloomParams;     // x bloom intensity, y bloom threshold, z/w unused
    float4 exposureParams;  // x exposure bias, y EDR headroom, z EDR on, w exposure key
    float4 cycleParams;     // x night factor, y time of day, z sun elevation, w day factor
    float4 weatherParams;   // M9 x rain, y wetness, z cloud cover, w lightning flash
    float4 postParams;      // M9 x film grain, y motion blur, z vignette, w reflection strength
};

// M28 warm lamp fill. Lockstep with M28LampUniforms in M28Core.swift (272
// bytes): 8 nearest lamp pool positions/colors and params = (count, radius,
// strength, passMode: 0 opaque, 1 additive overlay pass).
struct M28LampUniforms {
    float4 positions[8];
    float4 colors[8];
    float4 params;
};

// M34: clustered dynamic light table (16 lights). Lockstep with
// M34LightTable in M34Core.swift: 16 x float4 positions (xyz, radius),
// 16 x float4 colors (rgb, intensity), params = (count, night, clusterMode, 0).
struct M34LightTable {
    float4 positions[16];
    float4 colors[16];
    float4 params;
};

// M35 Phase 2 tables (lockstep with M35Core.swift).
struct M35Probe {
    float4 positionRadius;
    float4 colorStrength;
};

struct M35ProbeTable {
    M35Probe probes[8];
    float4 params;          // x probe count, y ssr steps, z ssr refine, w local probes
};

struct M35LightShadowTable {
    float4x4 matrices[4];
    float4 params[4];       // x light index, y bias, z strength, w enabled
};

struct M35PostUniforms {
    float4 params0;         // x GI strength, y GI enabled, z shaft strength, w shaft taps
    float4 params1;         // x distance fog, y high flag, z/w unused
};

struct M35GIUniforms {
    float4x4 invViewProjection;
    float4x4 viewProjection;
    float4 cameraPosition;
    float4 params0;         // x fullW, y fullH, z giW, w giH
    float4 params1;         // x time, y world radius, z strength, w taps
    float4 params2;         // x near, y far, z normal bias, w unused
};

// M34 soft smoke billboard instance (48 bytes).
struct M34SmokePuff {
    float4 centerSize;
    float4 colorOpacity;
    float4 params;
};

struct M34SmokeOut {
    float4 position [[position]];
    float2 uv;
    float4 colorOpacity;
    float4 params;
    float3 worldPos;
};

struct SSAOUniforms {
    float4x4 view;
    float4x4 projection;
    float4x4 invProjection;
    float4 params0; // radius, bias, intensity, samples
    float4 params1; // fullW, fullH, aoW, aoH
    float4 params2;
};

struct SSAOBlurUniforms {
    float4 params0; // aoW, aoH, fullW, fullH
    float4 params1; // near, far, depthSigma, unused
    float4 params2;
};

struct BloomUniforms {
    float4 params0; // srcTexelX, srcTexelY, threshold, applyThreshold
    float4 params1; // downWeight, upWeight, unused, unused
};

struct ExposureUniforms {
    float4 params0; // dt, key, minExposure, maxExposure
    float4 params1; // brightenSpeed, darkenSpeed, autoEnabled, unused
};

struct ReflectionUniforms {
    float4x4 viewProjection;
    float4x4 invViewProjection;
    float4x4 view;
    float4x4 projection;
    float4x4 invProjection;
    float4 cameraPosition;
    float4 params0; // fullW, fullH, reflectionW, reflectionH
    float4 params1; // time, unused, maxDistance, normalBias
    float4 params2; // denoise sigma, debug view, reflection strength, unused
};

// M23 PBR, environment and contact-shadow uniforms (64 bytes).
struct M23Uniforms {
    float4 envParams;      // x intensity, y mip count, z rotation, w enabled
    float4 materialParams; // x world cols, y world rows, z world scale, w character cols
    float4 pbrParams;      // x road normal, y sidewalk normal, z props normal, w character normal
    float4 contactParams;  // x contact strength, y radius, z height, w SSAO indirect strength
};

// Keep in lockstep with MeshVertex in ProceduralMesh.swift (80 bytes).
struct MeshVertex {
    float3 position;
    float3 normal;
    float3 color;
    float4 params; // x metallic, y roughness, z emissive strength, w material flag (0 normal, 1 wet street, 2 water, 20 atlas)
    float2 uv;     // M15 atlas UV within the cell rect (flag 20)
};

// M9 skinned character vertex, 112 bytes. Joints are four float indices.
// M25 adds uv for the face atlas on skin vertices.
struct SkinnedVertex {
    float3 position;
    float3 normal;
    float3 color;
    float4 params;   // metallic, roughness, emissive, material flag (13..16)
    float4 joints;
    float4 weights;
    float2 uv;
};

struct FullScreenOut {
    float4 position [[position]];
    float2 ndc;
};

struct MeshOut {
    float4 position [[position]];
    float3 worldPosition;
    float3 worldNormal;
    float3 color;
    float4 params;
    float2 uv;
};

// M19 scene output: colour + wetness alpha, and the reflection mask byte
// (bit 1 wet road, bit 2 ocean, bit 4 car clearcoat, bit 8 glass,
// bit 16 key storefront) in the second colour attachment.
struct SceneOut {
    float4 color [[color(0)]];
    float4 mask [[color(1)]];
    float4 indirect [[color(2)]];
};

struct ShadowOut {
    float4 position [[position]];
};

struct ShadowSample {
    float visibility;
    uint cascade;
};

struct RainOut {
    float4 position [[position]];
    float2 uv;
};

struct ReflectionSurface {
    float3 origin;
    float3 normal;
    float3 viewDir;
    float3 reflectDir;
    float wetness;
    bool valid;
};

static float2 fullScreenNDC(uint id) {
    uint x = (id << 1) & 2u;
    uint y = id & 2u;
    return float2(static_cast<float>(x), static_cast<float>(y)) * 2.0 - 1.0;
}

static float3 safeNormalize(float3 v, float3 fallback) {
    float l = length(v);
    if (l > 1.0000e-5 && l < 1.0000e20) {
        return v / l;
    }
    return fallback;
}

// MARK: - Wet street noise and ripples

// Keep in lockstep with Vice/Core/WetStreetMath.swift.
static float hash21(float2 p) {
    // M28: precision-safe hash so noise at world-scale coordinates (beach z
    // about -550) stays smooth instead of quantizing into stripes or blocks.
    float3 p3 = fract(float3(p.x, p.y, p.x) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

static float valueNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + float2(1.0, 0.0));
    float c = hash21(i + float2(0.0, 1.0));
    float d = hash21(i + float2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

static float fbmNoise(float2 p) {
    return 0.5 * valueNoise(p)
         + 0.25 * valueNoise(p * 2.03 + float2(17.1, 9.7))
         + 0.125 * valueNoise(p * 4.01 + float2(3.7, 21.3));
}

static float puddleMask(float2 xz) {
    float n = fbmNoise(xz * 0.11 + float2(3.7, 1.3));
    return smoothstep(0.40, 0.52, n);
}

static float2 rainRippleGradient(float2 xz, float time) {
    float2 grad = float2(0.0);
    float2 p = xz * 0.65 + float2(7.3, 3.1);
    float2 cell = floor(p);
    for (int dy = -1; dy <= 1; ++dy) {
        for (int dx = -1; dx <= 1; ++dx) {
            float2 c = cell + float2(float(dx), float(dy));
            float h = hash21(c + float2(17.0, 17.0));
            float ox = fract(hash21(c + float2(1.7, 1.7)));
            float oz = fract(hash21(c + float2(5.3, 5.3)));
            float2 d = p - (c + float2(ox, oz));
            float dist = length(d);
            float age = fract(time * (0.9 + h * 0.8) + h * 7.0);
            float radius = age * 0.85;
            float band = exp(-abs(dist - radius) * 26.0) * (1.0 - age);
            float wave = sin((dist - radius) * 30.0) * band;
            if (dist > 0.001) {
                grad += (d / dist) * wave;
            }
        }
    }
    return grad;
}

// MARK: - Sky

static float3 evaluateSky(float3 dir, float time, constant FrameUniforms &frame) {
    float y = dir.y;
    float3 sunDir = normalize(frame.sunDirection.xyz);
    float sunIntensity = frame.skyParams.z;

    // Scene-linear HDR sky gradient.
    float3 color = mix(frame.skyHorizonColor.rgb, frame.skyMiddleColor.rgb, smoothstep(0.0, 0.19, y));
    color = mix(color, frame.skyZenithColor.rgb, smoothstep(0.12, 0.64, y));
    // M14: warmer horizon band at dusk, cooler midday dome.
    float m14SkyWarm = clamp(frame.bloomParams.z * 4.0, -1.0, 1.0);
    color = mix(color, color * float3(1.0 + 0.10 * m14SkyWarm, 1.0 + 0.03 * m14SkyWarm, 1.0 - 0.08 * m14SkyWarm),
                0.40 * smoothstep(0.55, 0.0, y) * abs(m14SkyWarm));
    // M14 distant haze layer hugging the horizon.
    float m14HazeBand = 0.12 * exp(-abs(y - 0.018) * 20.0);
    color = mix(color, mix(frame.hazeColor.rgb, color, 0.40), m14HazeBand);

    // M17: warm dawn/dusk colour band driven by sun elevation.
    float m17SunElev = frame.cycleParams.z;
    float m17Twilight = exp(-pow(m17SunElev / 0.20, 2.0));
    float m17HorizonFalloff = 1.0 - smoothstep(0.02, 0.48, y);
    float m17Band = m17Twilight * m17HorizonFalloff * exp(-abs(y - 0.07) * 6.0);
    float3 m17BandColor = mix(color, frame.hazeColor.rgb * float3(1.16, 0.88, 0.72)
                                        + frame.sunLowColor.rgb * 0.18, 0.62);
    color = mix(color, m17BandColor, saturate(m17Band * 0.72));

    float rainAmt = saturate(frame.weatherParams.x);
    float cloudCover = saturate(frame.weatherParams.z);
    float lightning = saturate(frame.weatherParams.w);
    float m17Glow = max(frame.skyParams.w, 1.0);

    // M25 clouds: removed for a clean blue sky.
    // The probe sky shot showed the procedural layer read as translucent
    // cards, so the dome keeps its gradient, sun/moon, stars and haze only.
    // cloudDrift stays as the weather-driven drift step for sky effects.
    float cloudWind = 0.80 + 0.25 * saturate(cloudCover + rainAmt * 0.4);
    float2 cloudDrift = float2(0.0022 + 0.0040 * cloudCover, 0.0009 + 0.0016 * cloudCover) * cloudWind;
    float m25CloudDriftGate = cloudDrift.x * 0.0;

    // Overcast darkens the whole dome; lightning flashes grey-blue at a
    // distance, strongest near the horizon.
    color *= mix(1.0, 0.62, cloudCover * 0.75);
    color += float3(0.62, 0.70, 0.92) * lightning * (0.14 + 0.55 * pow(saturate(1.0 - y), 2.5));

    // Warm halo around the sun or moon, softened by cloud and rain haze.
    float sunVisibility = saturate(1.0 - cloudCover * 0.72 + m25CloudDriftGate);
    float sunDot = saturate(dot(dir, sunDir));
    color += frame.hazeColor.rgb * pow(sunDot, 4.0) * 0.22 * sunIntensity * sunVisibility * m17Glow;
    color += frame.hazeColor.rgb * pow(sunDot, 5.0) * 0.28 * sunIntensity * sunVisibility;
    color += frame.hazeColor.rgb * pow(sunDot, 42.0) * 0.60 * sunIntensity * sunVisibility;
    color += frame.hazeColor.rgb * pow(sunDot, 180.0) * 0.85 * sunIntensity * (0.35 + 0.65 * sunVisibility);
    // M26: soft warm sun halo and horizon haze. Keep in lockstep with
    // M26LightingRules.sunHaloStrength and horizonHazeStrength.
    float m26Halo = pow(sunDot, 6.0) * 0.26 + pow(sunDot, 36.0) * 0.42 + pow(sunDot, 140.0) * 0.55;
    float3 m26HaloColor = mix(frame.hazeColor.rgb, frame.sunLowColor.rgb, 0.35);
    color += m26HaloColor * m26Halo * 0.55 * sunIntensity * sunVisibility * (0.55 + 0.45 * m17Glow);
    float m26HorizonHaze = exp(-abs(y - 0.020) * 18.0);
    color = mix(color, mix(frame.hazeColor.rgb, frame.sunLowColor.rgb, 0.25),
                0.20 * m26HorizonHaze * (0.55 + 0.45 * m17Twilight));
    // M26: warm city glow along the horizon at night.
    float m26CityGlow = smoothstep(0.35, 0.85, frame.cycleParams.x) * exp(-abs(y) * 10.0)
        * smoothstep(-0.02, 0.16, y);
    color += float3(0.34, 0.21, 0.13) * m26CityGlow * 0.16;
    // M17 low sun glow along the horizon at dawn and dusk.
    float m17SunHorizon = pow(saturate(1.0 - y), 5.0) * m17Twilight * saturate(0.35 + 0.65 * sunVisibility);
    color += frame.sunLowColor.rgb * m17SunHorizon * 0.26 * m17Glow;

    // M35 soft sunset sun: a wider feathered disc with soft, shallow retro
    // bands and a broad warm bloom so the low sun reads as hazy light, not a
    // hard cut-out disc.
    float sunRadius = max(frame.skyParams.x, 0.01);
    float cosRadius = cos(sunRadius);
    float sunDotS = dot(dir, sunDir);
    float disc = smoothstep(cosRadius - 0.0008, cosRadius + 0.0050, sunDotS);
    float relY = (y - sunDir.y) / sunRadius;
    float depth = -relY;
    float gap = smoothstep(0.25, 0.36, depth) * (1.0 - smoothstep(0.36, 0.47, depth));
    gap += smoothstep(0.48, 0.59, depth) * (1.0 - smoothstep(0.62, 0.73, depth));
    gap += smoothstep(0.75, 0.86, depth) * (1.0 - smoothstep(0.90, 1.04, depth));
    float sunShape = disc * (1.0 - saturate(gap) * 0.55) * sunIntensity;
    float3 sunColor = mix(frame.sunLowColor.rgb, frame.sunHighColor.rgb, smoothstep(-0.85, 0.65, relY));
    color += sunColor * sunShape * 0.85;
    float3 m35SoftSun = mix(frame.sunLowColor.rgb, frame.hazeColor.rgb, 0.35);
    color += m35SoftSun * pow(sunDot, 18.0) * 0.20 * sunIntensity * (0.6 + 0.4 * sunVisibility);

    // Ocean below the horizon with a broken sun/moon reflection.
    float oceanMask = 1.0 - smoothstep(-0.018, 0.012, y);
    float oceanDepth = 1.0 - smoothstep(-0.42, 0.0, y);
    float3 ocean = mix(frame.oceanNearColor.rgb, frame.oceanFarColor.rgb, oceanDepth);

    float3 reflected = normalize(float3(dir.x, -dir.y, dir.z));
    float glint = saturate(dot(reflected, sunDir));
    ocean += frame.sunHighColor.rgb * pow(glint, 46.0) * 0.23 * sunIntensity;
    ocean += frame.hazeColor.rgb * pow(glint, 7.0) * 0.12 * sunIntensity;

    float ripple = 0.5 + 0.5 * sin(dir.x * 140.0 + sin(y * 210.0));
    ocean += frame.hazeColor.rgb * pow(glint, 18.0) * ripple * 0.16 * sunIntensity;
    color = mix(color, ocean, oceanMask);

    // Stars, two scales, only on clear nights: clouds and rain hide them.
    float starClear = (1.0 - smoothstep(0.15, 0.62, cloudCover)) * (1.0 - smoothstep(0.05, 0.35, rainAmt));
    float starAmount = frame.skyParams.y * smoothstep(0.35, 0.80, frame.cycleParams.x) * starClear * 1.35;
    if (starAmount > 0.001 && y > 0.02) {
        float3 star = float3(0.0);
        for (int layer = 0; layer < 2; ++layer) {
            float scale = (layer == 0) ? 90.0 : 160.0;
            float2 st = dir.xz / (abs(dir.y) + 0.28) * scale;
            float2 cell = floor(st);
            float2 local = fract(st) - 0.5;
            float layerOffset = float(layer) * 17.31;
            float h = fract(sin(dot(cell + float2(layerOffset, layerOffset * 0.37),
                                    float2(12.9898, 78.233))) * 43758.5453);
            float2 offset = (float2(fract(h * 13.7), fract(h * 71.3)) - 0.5) * 0.55;
            float d = length(local - offset);
            float threshold = (layer == 0) ? 0.955 : 0.940;
            float brightness = smoothstep(0.085, 0.0, d) * step(threshold, h);
            float twinkle = 0.65 + 0.35 * sin(time * (1.5 + h * 3.0) + h * 40.0);
            float layerWeight = (layer == 0) ? 1.0 : 0.55;
            star += float3(0.78, 0.86, 1.0) * brightness * twinkle * layerWeight;
        }
        color += star * starAmount * smoothstep(0.02, 0.25, y);
    }

    // Warm or cool haze right at the horizon line, thicker at twilight and in rain.
    float haze = exp(-abs(y) * 46.0);
    color += frame.hazeColor.rgb * haze * (0.32 + 0.10 * m17Twilight + 0.08 * rainAmt);

    return max(color, float3(0.0));
}

vertex FullScreenOut skyVertex(uint vertexID [[vertex_id]]) {
    FullScreenOut out;
    out.ndc = fullScreenNDC(vertexID);
    out.position = float4(out.ndc, 0.0, 1.0);
    return out;
}

fragment SceneOut skyFragment(FullScreenOut in [[stage_in]],
                              constant FrameUniforms &frame [[buffer(0)]]) {
    SceneOut out;
    out.mask = float4(0.0);
    float debugView = frame.fogParams.z;
    // Shadow debug view uses a flat dark backdrop so cascade colours read clearly.
    if (debugView > 0.5 && debugView < 1.5) {
        out.color = float4(0.012, 0.014, 0.022, 0.0);
        out.indirect = float4(0.0);
        return out;
    }

    float tanHalfFov = frame.misc.y;
    float aspect = frame.misc.z;
    float3 dir = normalize(frame.cameraForward.xyz
                           + frame.cameraRight.xyz * (in.ndc.x * aspect * tanHalfFov)
                           + frame.cameraUp.xyz * (in.ndc.y * tanHalfFov));
    float3 color = evaluateSky(dir, frame.misc.x, frame);
    // M23: sky is indirect light, so SSAO never darkens it.
    out.color = float4(0.0, 0.0, 0.0, 0.0);
    out.indirect = float4(color, 1.0);
    return out;
}

// M23 runtime sky capture: renders the current sky into the six cubemap faces.
vertex FullScreenOut envCaptureVertex(uint vertexID [[vertex_id]]) {
    FullScreenOut out;
    out.ndc = fullScreenNDC(vertexID);
    out.position = float4(out.ndc, 0.0, 1.0);
    return out;
}

fragment float4 envCaptureFragment(FullScreenOut in [[stage_in]],
                                   constant FrameUniforms &frame [[buffer(0)]],
                                   constant uint &face [[buffer(1)]]) {
    float u = in.ndc.x;
    float v = in.ndc.y;
    float3 dir;
    if (face == 0u) {
        dir = float3(1.0, -v, -u);
    } else if (face == 1u) {
        dir = float3(-1.0, -v, u);
    } else if (face == 2u) {
        dir = float3(u, 1.0, v);
    } else if (face == 3u) {
        dir = float3(u, -1.0, -v);
    } else if (face == 4u) {
        dir = float3(u, -v, 1.0);
    } else {
        dir = float3(-u, -v, -1.0);
    }
    dir = normalize(dir);
    float3 color = evaluateSky(dir, frame.misc.x, frame);
    if (dir.y < 0.0) {
        float ground = smoothstep(0.0, -0.25, dir.y);
        float3 groundCol = mix(frame.skyHorizonColor.rgb * 0.55, frame.groundAmbient.rgb * 1.6, ground);
        color = mix(color, groundCol, ground);
    }
    return float4(max(color, float3(0.0)), 1.0);
}

// MARK: - Geometry

vertex MeshOut meshVertex(uint vertexID [[vertex_id]],
                          device const MeshVertex *vertices [[buffer(0)]],
                          constant FrameUniforms &frame [[buffer(1)]]) {
    MeshVertex v = vertices[vertexID];
    float4 worldPosition = frame.model * float4(v.position, 1.0);
    float4 worldNormal = frame.model * float4(v.normal, 0.0);

    MeshOut out;
    out.position = frame.viewProjection * worldPosition;
    out.worldPosition = worldPosition.xyz;
    out.worldNormal = worldNormal.xyz;
    out.color = v.color;
    out.params = v.params;
    out.uv = v.uv;
    return out;
}

vertex ShadowOut shadowVertex(uint vertexID [[vertex_id]],
                              device const MeshVertex *vertices [[buffer(0)]],
                              constant FrameUniforms &frame [[buffer(1)]],
                              constant uint &cascadeIndex [[buffer(2)]]) {
    MeshVertex v = vertices[vertexID];
    float4x4 lightVP = frame.lightViewProjection2;
    if (cascadeIndex == 0u) {
        lightVP = frame.lightViewProjection0;
    } else if (cascadeIndex == 1u) {
        lightVP = frame.lightViewProjection1;
    }
    ShadowOut out;
    out.position = lightVP * frame.model * float4(v.position, 1.0);
    return out;
}


// M3 instanced city vertex shader. Vertices come from and shared prototype
// mesh; each instance supplies a model matrix.
vertex MeshOut cityVertex(uint vertexID [[vertex_id]],
                          uint instanceID [[instance_id]],
                          device const MeshVertex *vertices [[buffer(0)]],
                          device const float4x4 *instances [[buffer(1)]],
                          constant FrameUniforms &frame [[buffer(2)]]) {
    MeshVertex v = vertices[vertexID];
    float4x4 model = instances[instanceID];
    float4 worldPosition = model * float4(v.position, 1.0);
    float4 worldNormal = model * float4(v.normal, 0.0);

    // M5 foliage sway (flag 9): params.z carries the per-vertex sway weight.
    if (v.params.w > 8.5 && v.params.w < 9.5) {
        float weight = max(v.params.z, 0.0);
        float time = frame.misc.x;
        float phase = worldPosition.x * 0.31 + worldPosition.z * 0.24;
        worldPosition.x += (sin(time * 1.65 + phase) * 0.20 + sin(time * 3.3 + phase * 2.1) * 0.05) * weight;
        worldPosition.z += cos(time * 1.35 + phase * 0.8) * 0.15 * weight;
        worldPosition.y += sin(time * 2.2 + phase) * 0.045 * weight;
    }

    MeshOut out;
    out.position = frame.viewProjection * worldPosition;
    out.worldPosition = worldPosition.xyz;
    out.worldNormal = worldNormal.xyz;
    out.color = v.color;
    out.params = v.params;
    out.uv = v.uv;
    return out;
}

vertex ShadowOut cityShadowVertex(uint vertexID [[vertex_id]],
                                  uint instanceID [[instance_id]],
                                  device const MeshVertex *vertices [[buffer(0)]],
                                  device const float4x4 *instances [[buffer(1)]],
                                  constant FrameUniforms &frame [[buffer(2)]],
                                  constant uint &cascadeIndex [[buffer(3)]]) {
    MeshVertex v = vertices[vertexID];
    float4x4 model = instances[instanceID];
    float4x4 lightVP = frame.lightViewProjection2;
    if (cascadeIndex == 0u) {
        lightVP = frame.lightViewProjection0;
    } else if (cascadeIndex == 1u) {
        lightVP = frame.lightViewProjection1;
    }
    float4 worldPosition = model * float4(v.position, 1.0);
    if (v.params.w > 8.5 && v.params.w < 9.5) {
        float weight = max(v.params.z, 0.0);
        float time = frame.misc.x;
        float phase = worldPosition.x * 0.31 + worldPosition.z * 0.24;
        worldPosition.x += (sin(time * 1.65 + phase) * 0.20 + sin(time * 3.3 + phase * 2.1) * 0.05) * weight;
        worldPosition.z += cos(time * 1.35 + phase * 0.8) * 0.15 * weight;
    }
    ShadowOut out;
    out.position = lightVP * worldPosition;
    return out;
}

// M9 skinned characters: one shared mesh per archetype and 16 bone matrices
// per instance. The palette already includes the world transform.
vertex MeshOut skinnedVertex(uint vertexID [[vertex_id]],
                             uint instanceID [[instance_id]],
                             device const SkinnedVertex *vertices [[buffer(0)]],
                             device const float4x4 *palettes [[buffer(1)]],
                             constant FrameUniforms &frame [[buffer(2)]],
                             device const float4 *tints [[buffer(3)]]) {
    SkinnedVertex v = vertices[vertexID];
    uint base = instanceID * 16u;
    uint j0 = base + uint(v.joints.x + 0.5);
    uint j1 = base + uint(v.joints.y + 0.5);
    uint j2 = base + uint(v.joints.z + 0.5);
    uint j3 = base + uint(v.joints.w + 0.5);
    float4x4 skin = palettes[j0] * v.weights.x
                  + palettes[j1] * v.weights.y
                  + palettes[j2] * v.weights.z
                  + palettes[j3] * v.weights.w;
    float4 worldPosition = skin * float4(v.position, 1.0);
    float3 worldNormal = (skin * float4(v.normal, 0.0)).xyz;
    float nLen = length(worldNormal);
    worldNormal = nLen > 1.0e-5 ? worldNormal / nLen : float3(0.0, 1.0, 0.0);

    MeshOut out;
    out.position = frame.viewProjection * worldPosition;
    out.worldPosition = worldPosition.xyz;
    out.worldNormal = worldNormal;
    // M20 cloth tint: vary outfit colour per person; skin, hair and shoes
    // keep their archetype colour.
    float3 baseColor = v.color;
    if (v.params.w > 13.5 && v.params.w < 14.5) {
        baseColor = clamp(baseColor * tints[instanceID].rgb, 0.0, 1.0);
    }
    out.color = baseColor;
    out.params = v.params;
    out.uv = v.uv;
    return out;
}

vertex ShadowOut skinnedShadowVertex(uint vertexID [[vertex_id]],
                                     uint instanceID [[instance_id]],
                                     device const SkinnedVertex *vertices [[buffer(0)]],
                                     device const float4x4 *palettes [[buffer(1)]],
                                     constant FrameUniforms &frame [[buffer(2)]],
                                     constant uint &cascadeIndex [[buffer(3)]]) {
    SkinnedVertex v = vertices[vertexID];
    uint base = instanceID * 16u;
    uint j0 = base + uint(v.joints.x + 0.5);
    uint j1 = base + uint(v.joints.y + 0.5);
    uint j2 = base + uint(v.joints.z + 0.5);
    uint j3 = base + uint(v.joints.w + 0.5);
    float4x4 skin = palettes[j0] * v.weights.x
                  + palettes[j1] * v.weights.y
                  + palettes[j2] * v.weights.z
                  + palettes[j3] * v.weights.w;
    float4 worldPosition = skin * float4(v.position, 1.0);
    float4x4 lightVP = frame.lightViewProjection2;
    if (cascadeIndex == 0u) {
        lightVP = frame.lightViewProjection0;
    } else if (cascadeIndex == 1u) {
        lightVP = frame.lightViewProjection1;
    }
    ShadowOut out;
    out.position = lightVP * worldPosition;
    return out;
}

// MARK: - Cascaded shadows

static float4x4 lightMatrixForCascade(constant FrameUniforms &frame, uint cascade) {
    if (cascade == 0u) {
        return frame.lightViewProjection0;
    }
    if (cascade == 1u) {
        return frame.lightViewProjection1;
    }
    return frame.lightViewProjection2;
}

// 3x3 PCF with normal offset and slope-scaled depth bias. The normal offset
// removes acne on slopes that face away from the light; the depth bias grows
// as N.L falls, which is the grazing-angle case where depth error is largest.
static ShadowSample sampleShadowCascades(constant FrameUniforms &frame,
                                         float3 worldPos,
                                         float3 normal,
                                         float3 keyLightDir,
                                         depth2d<float, access::sample> shadow0,
                                         depth2d<float, access::sample> shadow1,
                                         depth2d<float, access::sample> shadow2) {
    ShadowSample result;
    result.visibility = 1.0;
    result.cascade = 0u;

    float cascadeCount = frame.cascadeSplits.w;
    float distanceToCamera = length(worldPos - frame.cameraPosition.xyz);
    uint cascade = 0u;
    if (cascadeCount > 1.5 && distanceToCamera > frame.cascadeSplits.x) {
        cascade = 1u;
    }
    if (cascadeCount > 2.5 && distanceToCamera > frame.cascadeSplits.y) {
        cascade = 2u;
    }
    float maxSplit = (cascadeCount > 2.5) ? frame.cascadeSplits.z
                    : ((cascadeCount > 1.5) ? frame.cascadeSplits.y : frame.cascadeSplits.x);
    if (distanceToCamera > maxSplit) {
        return result;
    }
    result.cascade = cascade;

    float4x4 lightVP = lightMatrixForCascade(frame, cascade);
    float invResolution = (cascade == 0u) ? frame.cascadeTexelSizes.x
                        : ((cascade == 1u) ? frame.cascadeTexelSizes.y : frame.cascadeTexelSizes.z);

    // Recover the world size of one shadow texel from the orthographic matrix:
    // the first three entries of row 0 are (1 / halfExtent) * lightView row 0,
    // a unit vector, so their length is 1 / halfExtent.
    float3 row0 = float3(lightVP[0].x, lightVP[1].x, lightVP[2].x);
    float invHalfExtent = max(length(row0), 1.0e-6);
    float halfExtent = 1.0 / invHalfExtent;
    float texelWorld = 2.0 * halfExtent * invResolution;

    float NdotL = saturate(dot(normal, keyLightDir));
    float normalOffset = texelWorld * frame.shadowParams.y * (1.0 + (1.0 - NdotL) * 2.0);
    float3 offsetPos = worldPos + normal * normalOffset;

    float4 clip = lightVP * float4(offsetPos, 1.0);
    if (clip.w <= 0.00001) {
        return result;
    }
    float3 ndc = clip.xyz / clip.w;
    float2 uv = float2(ndc.x * 0.5 + 0.5, 0.5 - ndc.y * 0.5);
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0 || ndc.z < 0.0 || ndc.z > 1.0) {
        return result;
    }

    float slopeBias = frame.shadowParams.x * (1.0 + (1.0 - NdotL) * 2.5);
    float compareDepth = ndc.z - slopeBias;
    // M28: widen the 3x3 PCF footprint at night so shadows stay soft.
    float m28NightSoft = smoothstep(0.12, 0.55, saturate(frame.cycleParams.x));
    // M34: wider soft PCF kernel on medium/high (shadowParams.w), night soft.
    float m34PcfWide = 1.0 + 0.85 * saturate(frame.shadowParams.w);
    float pcfStep = invResolution * frame.shadowParams.z * (1.0 + 1.35 * m28NightSoft) * m34PcfWide;

    constexpr sampler shadowSampler(coord::normalized,
                                    filter::linear,
                                    address::clamp_to_edge,
                                    compare_func::less_equal);

    float sum = 0.0;
    for (int dy = -1; dy <= 1; ++dy) {
        for (int dx = -1; dx <= 1; ++dx) {
            float2 sampleUV = uv + float2(float(dx), float(dy)) * pcfStep;
            if (cascade == 0u) {
                sum += shadow0.sample_compare(shadowSampler, sampleUV, compareDepth);
            } else if (cascade == 1u) {
                sum += shadow1.sample_compare(shadowSampler, sampleUV, compareDepth);
            } else {
                sum += shadow2.sample_compare(shadowSampler, sampleUV, compareDepth);
            }
        }
    }
    result.visibility = sum / 9.0;
    return result;
}

// MARK: - PBR mesh with wet street material

#define VICE_PI 3.14159265359

static float3 evaluateDirectLight(float3 normal,
                                  float3 viewDir,
                                  float3 F0,
                                  float3 diffuseColor,
                                  float roughness,
                                  float NdotV,
                                  float3 lightDir,
                                  float3 radiance) {
    float NdotL = saturate(dot(normal, lightDir));
    if (NdotL <= 0.0001) {
        return float3(0.0);
    }

    float3 halfVector = normalize(viewDir + lightDir);
    float NdotH = saturate(dot(normal, halfVector));
    float HdotV = saturate(dot(halfVector, viewDir));

    // Trowbridge-Reitz GGX distribution.
    float alpha = roughness * roughness;
    float alpha2 = alpha * alpha;
    float denominator = NdotH * NdotH * (alpha2 - 1.0) + 1.0;
    float distribution = alpha2 / (VICE_PI * denominator * denominator + 1.0e-6);

    // Schlick-GGX geometry term.
    float k = roughness + 1.0;
    k = (k * k) / 8.0;
    float geometry = (NdotV / (NdotV * (1.0 - k) + k + 1.0e-5))
                   * (NdotL / (NdotL * (1.0 - k) + k + 1.0e-5));

    // Fresnel-Schlick.
    float3 fresnel = F0 + (float3(1.0) - F0) * pow(1.0 - HdotV, 5.0);

    float3 specular = (distribution * geometry) * fresnel / max(4.0 * NdotV * NdotL, 1.0e-4);
    float3 diffuse = (float3(1.0) - fresnel) * diffuseColor / VICE_PI;
    return (diffuse + specular) * radiance * NdotL;
}

// M23 split-sum environment BRDF approximation (Karis mobile fit).
static float2 m23EnvBRDF(float3 f0, float roughness, float nDotV) {
    float r = saturate(roughness);
    float v = saturate(nDotV);
    float4 c0 = float4(-1.0, -0.0275, -0.572, 0.022);
    float4 c1 = float4(1.0, 0.0425, 1.04, -0.04);
    float4 r0 = c0 * r + c1;
    float a004 = min(r0.x * r0.x, exp2(-9.28 * v)) * r0.x + r0.y;
    float a = -1.04 * a004 + r0.z;
    float b = 1.04 * a004 + r0.w;
    return float2(a, b);
}

struct M23Frame {
    float3 t;
    float3 b;
};

static M23Frame m23CotangentFrame(float3 normal, float3 worldPos, float2 uv) {
    float3 dp1 = dfdx(worldPos);
    float3 dp2 = dfdy(worldPos);
    float2 duv1 = dfdx(uv);
    float2 duv2 = dfdy(uv);
    float3 dp2perp = cross(dp2, normal);
    float3 dp1perp = cross(normal, dp1);
    float3 t = dp2perp * duv1.x + dp1perp * duv2.x;
    float3 b = dp2perp * duv1.y + dp1perp * duv2.y;
    float invmax = rsqrt(max(dot(t, t), dot(b, b)) + 1.0e-8);
    M23Frame f;
    f.t = t * invmax;
    f.b = b * invmax;
    return f;
}

fragment SceneOut meshFragment(MeshOut in [[stage_in]],
                               constant FrameUniforms &frame [[buffer(0)]],
                               constant M23Uniforms &m23 [[buffer(1)]],
                               constant M28LampUniforms &m28Lamps [[buffer(2)]],
                               constant M34LightTable &m34Lights [[buffer(3)]],
                               constant M35LightShadowTable &m35Shadows [[buffer(4)]],
                             depth2d<float, access::sample> shadow0 [[texture(0)]],
                             depth2d<float, access::sample> shadow1 [[texture(1)]],
                             depth2d<float, access::sample> shadow2 [[texture(2)]],
                             texture2d<float, access::sample> detailTexture [[texture(3)]],
                             texture2d<float, access::sample> worldAtlas [[texture(4)]],
                             texture2d<float, access::sample> m21RoadAlbedo [[texture(5)]],
                             texture2d<float, access::sample> m21RoadNormalRough [[texture(6)]],
                             texture2d<float, access::sample> m21SidewalkAlbedo [[texture(7)]],
                             texture2d<float, access::sample> m21SidewalkNormalRough [[texture(8)]],
                             texture2d<float, access::sample> m21AtlasNormalRough [[texture(9)]],
                             texture2d<float, access::sample> m21AtlasEmissive [[texture(10)]],
                             texture2d<float, access::sample> m21CarPaintNormalRough [[texture(11)]],
                             texture2d<float, access::sample> m22PropsAtlas [[texture(12)]],
                             texturecube<float, access::sample> m23Environment [[texture(13)]],
                             texture2d<float, access::sample> m23WorldAlbedo [[texture(14)]],
                             texture2d<float, access::sample> m23WorldNormal [[texture(15)]],
                             texture2d<float, access::sample> m23WorldORM [[texture(16)]],
                             texture2d<float, access::sample> m23RoadORM [[texture(17)]],
                             texture2d<float, access::sample> m23SidewalkORM [[texture(18)]],
                             texture2d<float, access::sample> m23CarPaintORM [[texture(19)]],
                             texture2d<float, access::sample> m23PropsNormal [[texture(20)]],
                             texture2d<float, access::sample> m23PropsORM [[texture(21)]],
                             texture2d<float, access::sample> m23CharacterAlbedo [[texture(22)]],
                             texture2d<float, access::sample> m23CharacterNormal [[texture(23)]],
                             texture2d<float, access::sample> m23CharacterORM [[texture(24)]],
                             texture2d<float, access::sample> m23AtlasORM [[texture(25)]],
                             texture2d<float, access::sample> m25SignAtlas [[texture(26)]],
                             texture2d<float, access::sample> m25FaceAtlas [[texture(27)]],
                             depth2d<float, access::sample> m35Shadow0 [[texture(28)]],
                             depth2d<float, access::sample> m35Shadow1 [[texture(29)]],
                             depth2d<float, access::sample> m35Shadow2 [[texture(30)]]) {
    // M36: iOS simulators expose at most 31 fragment textures (indices 0-30),
    // so the mesh pass binds three local shadow tiles (28-30) and the fourth
    // nearby light falls back to unshadowed local light.
    float3 normal = normalize(in.worldNormal);
    float3 toCamera = frame.cameraPosition.xyz - in.worldPosition;
    float3 viewDir = toCamera / max(length(toCamera), 1.0e-5);
    float NdotV = saturate(dot(normal, viewDir));
    float NdotVClamped = max(NdotV, 1.0e-4);

    float3 baseColor = in.color;
    float metallic = saturate(in.params.x);
    float roughness = clamp(in.params.y, 0.045, 1.0);
    float materialFlag = in.params.w;
    // M33 pass 7: soft smoke material (flag 31). Smoke gets gentle self light
    // day and night and bypasses shadow, AO and detail modulation so the puffs
    // stay smooth and soft without shadow-map ripples or banded undersides.
    float m33Smoke = (materialFlag > 30.5 && materialFlag < 31.5) ? 1.0 : 0.0;
    // M34: flag 32 car glass. M35 keeps it opaque in the mesh pass on every
    // tier so closed cabins read solid and seats never show through windows.
    float m34Glass = (materialFlag > 31.5 && materialFlag < 32.5) ? 1.0 : 0.0;
    float m34High = saturate(frame.shadowParams.w);
    // M35: flag 34 clear headlight lens. High/medium discard it in the opaque
    // pass and draw it with the blended lens branch; Low draws it opaque with
    // a pale tint and environment sheen.
    float m35Lens = (materialFlag > 33.5 && materialFlag < 34.5) ? 1.0 : 0.0;
    if (m35Lens > 0.5 && m34High > 0.5) {
        discard_fragment();
    }
    float emissiveStrength = (materialFlag > 8.5 && materialFlag < 9.5) ? 0.0 : max(in.params.z, 0.0);
    float wetness = 0.0;
    float night = saturate(frame.cycleParams.x);
    float rainAmt = saturate(frame.weatherParams.x);
    float weatherWet = saturate(frame.weatherParams.y);
    float postReflect = saturate(frame.postParams.w);
    float m17Glow = max(frame.skyParams.w, 1.0);
    // M21: golden-hour band and night glow weights (fill and bounce now come
    // from the M23 PBR environment plus the hemisphere fill below).
    float m21Golden = exp(-pow((frame.cycleParams.z - 0.16) / 0.20, 2.0));
    float m21Night = saturate(frame.cycleParams.x);

    // M28 additive overlay pass (passMode 1) draws only flag-29 glass panes
    // and flag-25 pools; everything else in a re-drawn store prototype is
    // discarded so the opaque interior is never added twice.
    float m28PassMode = m28Lamps.params.w;
    if (m28PassMode > 0.5) {
        if (!(materialFlag > 28.5 && materialFlag < 29.5) && !(materialFlag > 24.5 && materialFlag < 25.5)) {
            discard_fragment();
        }
    }

    // M28 Tide Mart glass panes (flag 29): discarded in the opaque pass so
    // the shop interior stays visible; the additive overlay pass adds a
    // subtle fresnel reflection of the sky and key light only.
    if (materialFlag > 28.5 && materialFlag < 29.5) {
        if (m28PassMode < 0.5) {
            discard_fragment();
        }
        float paneFresnel = pow(saturate(1.0 - NdotV), 3.2);
        float3 paneTint = float3(0.58, 0.74, 0.80);
        constexpr sampler m28PaneSampler(coord::normalized, filter::linear, mip_filter::linear, address::clamp_to_edge);
        float3 paneEnv = m23Environment.sample(m28PaneSampler, reflect(-viewDir, normal), level(1.0)).rgb;
        float3 paneLit = paneEnv * (0.04 + 0.22 * paneFresnel) * 0.62;
        paneLit += mix(float3(0.58, 0.74, 0.80), baseColor, 0.35) * paneFresnel * 0.20;
        float3 paneSun = reflect(-viewDir, normal);
        paneLit += frame.keyLightColor.rgb * pow(saturate(dot(paneSun, normalize(frame.keyLightDirection.xyz))), 32.0) * 0.22 * (1.0 - 0.6 * night);
        paneLit += paneTint * 0.018 + float3(0.02, 0.03, 0.04) * night * paneFresnel;
        SceneOut paneOut;
        paneOut.color = float4(max(paneLit, float3(0.0)), 0.0);
        paneOut.indirect = float4(0.0);
        paneOut.mask = float4(0.0);
        return paneOut;
    }

    // M25 soft light pools (flag 25): one radial quad, discarded in daylight.
    if (materialFlag > 24.5 && materialFlag < 25.5) {
        // M27 additive pool pass: the pool prototype is drawn after the opaque
        // city with additive blending, so the fragment outputs pure light.
        // M28: wider pool (UV scale 0.78) with a gentler edge power 2.1 and
        // stronger warm output; old core was pow(saturate(1.0 - poolR), 2.8).
        // The fragment is discarded beyond r = 1; no dark quad, no hard edge.
        float poolGate = smoothstep(0.08, 0.42, night);
        if (poolGate < 0.01) {
            discard_fragment();
        }
        float2 poolUV = (in.uv * 2.0 - 1.0) / 0.78;
        float poolR = length(poolUV);
        if (poolR >= 1.0) {
            discard_fragment();
        }
        float falloff = pow(saturate(1.0 - poolR), 2.1);
        if (falloff < 0.0012) {
            discard_fragment();
        }
        float strength = max(in.params.z, 0.0);
        // M26: warmer, slightly stronger streetlight pool with a soft core.
        float3 poolTint = mix(float3(1.0, 0.72, 0.42), float3(1.0, 0.88, 0.66), saturate(falloff * 1.3));
        float3 poolLit = baseColor * poolTint * (falloff * strength * poolGate * 1.72);
        poolLit += baseColor * float3(1.0, 0.90, 0.72) * (pow(saturate(1.0 - poolR), 4.6) * strength * poolGate * 0.30);
        SceneOut poolOut;
        poolOut.color = float4(poolLit, 0.0);
        poolOut.mask = float4(0.0);
        poolOut.indirect = float4(0.0);
        return poolOut;
    }

    // M9 load-time detail map: RG normal XY, B roughness variation, A grime.
    constexpr sampler detailSampler(coord::normalized, filter::linear, mip_filter::linear, address::repeat, max_anisotropy(8));
    float2 detailUV = in.worldPosition.xz * 0.37 + float2(in.worldPosition.y * 0.23, in.worldPosition.y * 0.19);
    float4 detail = detailTexture.sample(detailSampler, detailUV);
    float detailNx = detail.r * 2.0 - 1.0;
    float detailNy = detail.g * 2.0 - 1.0;
    float detailRough = detail.b;
    float detailDirt = detail.a;
    float glassAmount = 0.0;
    float clearcoat = 0.0;
    float ao = 1.0;
    float roadRough = 0.68;
    constexpr sampler m23RepeatSampler(coord::normalized, filter::linear, mip_filter::linear, address::repeat, max_anisotropy(8));
    constexpr sampler m23ClampSampler(coord::normalized, filter::linear, mip_filter::linear, address::clamp_to_edge, max_anisotropy(8));
    constexpr sampler m23EnvSampler(coord::normalized, filter::linear, mip_filter::linear, address::clamp_to_edge);
    bool detailAllowed = !(materialFlag > 1.5 && materialFlag < 2.5)
        && !(materialFlag > 2.5 && materialFlag < 4.5)
        && !(materialFlag > 7.5 && materialFlag < 8.5)
        && !(materialFlag > 8.5 && materialFlag < 9.5)
        && !(materialFlag > 10.5 && materialFlag < 11.5)
        && !(materialFlag > 16.5 && materialFlag < 18.5)
        && !(materialFlag > 24.5 && materialFlag < 25.5)
        && !(materialFlag > 27.5 && materialFlag < 28.5)
        && !(materialFlag > 31.5 && materialFlag < 32.5)
        && materialFlag < 21.5;
    if (detailAllowed) {
        // M25: detail map is a subtle breakup, never a speckle source.
        float detailScale = (materialFlag > 12.5 && materialFlag < 16.5) ? 0.025 : 0.045;
        normal = normalize(normal + float3(detailNx, 0.0, detailNy) * detailScale);
        roughness = clamp(roughness + (detailRough - 0.5) * 0.08, 0.045, 1.0);
        baseColor *= 0.93 + 0.10 * detailDirt;
    }

    // Wet street (flag 1) and ocean water (flag 2): procedural puddles,
    // roughness variation, darkening, and animated rain ripples.
    // Flags 3+ are lamps and beams, never wet surfaces.
    if (materialFlag > 0.5 && materialFlag < 2.5) {
        float time = frame.misc.x;
        bool isWater = materialFlag > 1.5;
        if (!isWater) {
            // M21 road PBR: worn asphalt albedo, cracks and patches in the
            // normal map, and roughness/wear from the packed map.
            constexpr sampler m21RoadSampler(coord::normalized, filter::linear, mip_filter::linear, address::repeat, max_anisotropy(8));
            float2 roadUV = in.worldPosition.xz * 0.12;
            float3 roadAlbedo = m21RoadAlbedo.sample(m21RoadSampler, roadUV).rgb;
            float4 roadNR = m21RoadNormalRough.sample(m21RoadSampler, roadUV);
            float3 roadN = roadNR.xyz * 2.0 - 1.0;
            float3 roadORM = m23RoadORM.sample(m21RoadSampler, roadUV).rgb;
            roadRough = clamp(roadORM.g, 0.05, 1.0);
            ao = roadORM.r;
            // M35 rebuilt asphalt: worn charcoal aggregate from the packed
            // albedo, neutral night tint, fine normal detail and matte damp
            // roughness instead of a flat dark sheet.
            baseColor = mix(baseColor, roadAlbedo * float3(0.92, 0.90, 0.88), 0.94);
            baseColor *= 0.90 + 0.18 * roadNR.a;
            float m26RoadNight = smoothstep(0.12, 0.55, night);
            baseColor *= mix(float3(1.0), float3(0.80, 0.82, 0.86), m26RoadNight);
            normal = normalize(normal + float3(roadN.x, 0.0, roadN.y) * m23.pbrParams.x * 0.85);
            roughness = clamp(mix(0.46, roadRough, 0.78) + (roadNR.b - 0.5) * 0.10, 0.24, 0.96);
        }
        float baseMask = isWater ? 1.0 : puddleMask(in.worldPosition.xz);
        float puddle = isWater ? 1.0 : saturate(baseMask * smoothstep(0.08, 0.72, weatherWet) + weatherWet * 0.10);
        // M37: stronger falling-rain ripple rings on wet roads.
        float rippleStrength = (isWater ? 0.24 : 0.15) * saturate(rainAmt + weatherWet * 0.40);
        float2 ripple = rainRippleGradient(in.worldPosition.xz * (isWater ? 1.5 : 1.0), time) * rippleStrength;
        float asphaltNormal = isWater ? 0.04 : 0.20;
        normal = normalize(normal + float3(detailNx, 0.0, detailNy) * asphaltNormal
                           + float3(ripple.x, 0.0, ripple.y));

        wetness = isWater ? 1.0 : saturate(puddle + weatherWet * 0.16) * postReflect;
        metallic = isWater ? 0.0 : 0.0;
        roughness = isWater ? 0.035 : clamp(mix(roadRough, 0.035, puddle) + (detailRough - 0.5) * 0.22 * (1.0 - puddle), 0.03, 1.0);
        if (isWater) {
            // M26 water: shallow turquoise near shore, deep blue offshore,
            // animated white foam edge, wave normal detail and golden-hour
            // sun glitter. M27: the shoreline follows an irregular curved waterline;
            // M28: the water, wet sand and foam share the exact M28ShoreRules
            // curve with a thin lacy foam edge and calmer glint.
            // M28: shoreline is chunk-local (150 m beach chunks) so the foam
            // curve matches the sand and water geometry exactly.
            float m28ChunkCx = -525.0 + 150.0 * floor((in.worldPosition.x + 600.0) / 150.0);
            float m28LocalX = in.worldPosition.x - m28ChunkCx;
            float m28ShorePhase = m28LocalX * 0.041887902;
            float m28ShoreOffset = 3.2 * sin(m28ShorePhase + 0.35)
                + 1.6 * sin(2.0 * m28ShorePhase + 1.9);
            float shore = saturate(1.0 + (in.worldPosition.z - (-552.0 + m28ShoreOffset)) / 60.0);
            float3 deepWater = float3(0.012, 0.055, 0.090);
            float3 shallowWater = float3(0.050, 0.42, 0.40);
            baseColor = mix(deepWater, shallowWater, smoothstep(0.58, 0.985, shore));
            float foamPhase = 0.5 + 0.5 * sin(time * 0.55 + in.worldPosition.x * 0.18);
            float foamLace = fbmNoise(in.worldPosition.xz * float2(4.0, 5.5) + float2(time * 0.06, -time * 0.12));
            float foamLace2 = fbmNoise(in.worldPosition.xz * float2(9.0, 11.0) + float2(-time * 0.05, time * 0.08));
            float foamLace3 = fbmNoise(in.worldPosition.xz * float2(18.0, 22.0) + float2(time * 0.04, time * 0.07));
            float foamMask = smoothstep(0.44, 0.56, foamLace) * smoothstep(0.40, 0.54, foamLace2);
            foamMask *= 1.0 - 0.55 * smoothstep(0.55, 0.68, foamLace3);
            // Seaward distance in metres from the shared curved waterline.
            float seaDist = (-552.0 + m28ShoreOffset) - in.worldPosition.z;
            float edgeN = seaDist + 0.08 * (foamPhase - 0.5) + 0.12 * (foamLace - 0.5);
            float swash = smoothstep(0.02, 0.06, edgeN) * (1.0 - smoothstep(0.08, 0.16, edgeN));
            float foamEdge = smoothstep(0.02, 0.10, edgeN) * (1.0 - smoothstep(0.25, 0.65, edgeN));
            float foamTrail = smoothstep(0.50, 0.90, edgeN) * (1.0 - smoothstep(0.90, 1.50, edgeN));
            float foamSoft = smoothstep(0.15, 0.50, edgeN) * (1.0 - smoothstep(0.60, 1.10, edgeN)) * foamMask * 0.35;
            float foamRaw = foamEdge * (0.18 + 0.72 * foamMask)
                + foamTrail * (0.10 + 0.55 * foamMask) + foamSoft + swash * 0.85;
            float foam = smoothstep(0.08, 0.72, foamRaw);
            baseColor = mix(baseColor, float3(0.90, 0.95, 0.95), foam * 0.78);
            float waveA = fbmNoise(in.worldPosition.xz * 0.16 + float2(time * 0.09, 0.0));
            float waveB = fbmNoise(in.worldPosition.xz * 0.33 - float2(0.0, time * 0.10));
            float waveFade = 1.0 - smoothstep(0.82, 1.0, shore);
            normal = normalize(normal + float3((waveA - 0.5) * 0.032, 0.0, (waveB - 0.5) * 0.032) * waveFade);
            float3 waterR = reflect(-viewDir, normal);
            float waterGlint = pow(saturate(dot(waterR, normalize(frame.sunDirection.xyz))), 72.0);
            baseColor += frame.sunHighColor.rgb * waterGlint * 0.065 * (1.0 - night);
        } else {
            // Dry asphalt is lighter and matte; rain darkens it further and
            // puddles turn into dark mirrors. Wetness carries a neon tint at
            // night, boosted by rain, so the street glows under the signs.
            float m17StreetWet = saturate(weatherWet + rainAmt * 0.28);
            baseColor *= mix(1.0, 0.42, m17StreetWet);
            baseColor *= 0.86 + 0.24 * detailDirt + 0.10 * (detailRough - 0.5);
            baseColor *= mix(1.0, 0.42, puddle);
            baseColor += float3(0.004, 0.005, 0.006) * (1.0 - puddle);
            baseColor += float3(0.012, 0.014, 0.018) * night * puddle
                       * (0.5 + 0.5 * weatherWet + 0.25 * rainAmt);
        }
        // Recompute view-dependent values with the rippled normal.
        NdotV = saturate(dot(normal, viewDir));
        NdotVClamped = max(NdotV, 1.0e-4);
    }

    // M14 character materials: skin (13), cloth (14), hair (15), shoe (16).
    if (materialFlag > 12.5 && materialFlag < 16.5) {
        float3 wp = in.worldPosition;
        float fres = pow(1.0 - NdotV, 2.4);
        if (materialFlag < 13.5) {
            // Skin: soft top-light wrap and a warm rim instead of flat plastic.
            float pores = fbmNoise(wp.xz * 26.0 + float2(wp.y * 21.0, 3.4));
            baseColor *= 0.92 + 0.10 * saturate(normal.y * 0.5 + 0.5) + 0.035 * (pores - 0.5);
            roughness = clamp(roughness * 0.84 + 0.035 + (pores - 0.5) * 0.05, 0.26, 0.72);
            baseColor += float3(0.125, 0.068, 0.050) * fres * 0.30;
        } else if (materialFlag < 14.5) {
            // Cloth: woven micro-pattern and darker stitched seams.
            float weave = 0.5 + 0.5 * sin(wp.x * 38.0 + wp.y * 11.0) * sin(wp.z * 38.0 + wp.y * 11.0);
            float seamLine = smoothstep(0.060, 0.0, abs(fract(wp.y * 2.2 + wp.x * 0.08) - 0.5) - 0.010);
            baseColor *= 0.93 + 0.07 * weave;
            baseColor *= 1.0 - 0.10 * seamLine;
            baseColor += float3(0.060, 0.062, 0.070) * fres * 0.20;
            roughness = clamp(roughness + (weave - 0.5) * 0.06, 0.55, 1.0);
        } else if (materialFlag < 15.5) {
            // Hair: strand striations and a soft specular sheen.
            float strand = 0.5 + 0.5 * sin((wp.x + wp.z) * 130.0 + wp.y * 40.0);
            baseColor *= 0.86 + 0.18 * strand;
            baseColor += float3(0.08, 0.07, 0.06) * fres * 0.18;
            roughness = clamp(roughness - 0.06, 0.34, 0.85);
        } else {
            // Shoe leather: slightly polished with a restrained rim.
            baseColor *= 0.94 + 0.08 * saturate(normal.y);
            roughness = clamp(roughness * 0.88, 0.28, 0.80);
            baseColor += float3(0.06, 0.06, 0.07) * fres * 0.12;
        }
        NdotV = saturate(dot(normal, viewDir));
        NdotVClamped = max(NdotV, 1.0e-4);
    }

    // M23 character PBR atlas: skin, cloth, hair and leather cells with
    // triplanar albedo, normal and ORM maps.
    if (materialFlag > 12.5 && materialFlag < 16.5) {
        int cell = min(max(int(floor(materialFlag + 0.5)) - 13, 0), 3);
        float2 cellOrigin = float2(float(cell % 2), float(cell / 2)) * 0.5;
        float3 an = abs(normal);
        float2 cuv;
        float3 T;
        float3 B;
        if (an.y >= an.x && an.y >= an.z) {
            cuv = in.worldPosition.xz;
            T = float3(1.0, 0.0, 0.0);
            B = float3(0.0, 0.0, 1.0);
        } else if (an.x >= an.z) {
            cuv = in.worldPosition.zy;
            T = float3(0.0, 0.0, 1.0);
            B = float3(0.0, 1.0, 0.0);
        } else {
            cuv = in.worldPosition.xy;
            T = float3(1.0, 0.0, 0.0);
            B = float3(0.0, 1.0, 0.0);
        }
        // M27 2x cloth atlas: sample strictly inside the 0.5 cell without
        // wrapping past its edge, so skin, cloth, hair and leather stay clean.
        float2 cuv2 = cellOrigin + fract(cuv * 0.82) * 0.44 + 0.03;
        float3 cAlb = m23CharacterAlbedo.sample(m23ClampSampler, cuv2).rgb;
        float3 cN = m23CharacterNormal.sample(m23ClampSampler, cuv2).rgb * 2.0 - 1.0;
        float3 cORM = m23CharacterORM.sample(m23ClampSampler, cuv2).rgb;
        // M25 face atlas: skin vertices on the head carry face UVs.
        float faceMask = (materialFlag > 12.5 && materialFlag < 13.5 && (in.uv.x + in.uv.y) > 0.001) ? 1.0 : 0.0;
        if (faceMask > 0.5) {
            constexpr sampler faceSampler(coord::normalized, filter::linear, mip_filter::linear, address::clamp_to_edge, max_anisotropy(8));
            float3 faceColor = m25FaceAtlas.sample(faceSampler, in.uv).rgb;
            // M26: redrawn face atlas with white sclera, dark iris, upper lid,
            // brows, nose shading and defined lips. Keep in lockstep with
            // M26MaterialRules.faceAtlasMix.
            baseColor = mix(baseColor, faceColor * float3(1.04, 0.99, 0.93), 0.98);
            // M36: lift saturation and contrast so brows, eyes, noses and
            // lips read at gameplay distance and under night lighting.
            float fcLum = dot(baseColor, float3(0.2126, 0.7152, 0.0722));
            baseColor = mix(float3(fcLum), baseColor, 1.26);
            baseColor = clamp((baseColor - 0.5) * 1.28 + 0.5, 0.0, 1.0);
        }
        baseColor = mix(baseColor, cAlb * in.color * 1.18, 0.34 * (1.0 - faceMask));
        normal = normalize(normal + T * cN.x * m23.pbrParams.w * 0.45 * (1.0 - 0.80 * faceMask) + B * cN.y * m23.pbrParams.w * 0.45 * (1.0 - 0.80 * faceMask));
        ao = cORM.r;
        roughness = clamp(mix(roughness, cORM.g, 0.45), 0.08, 1.0);
        metallic = cORM.b;
        NdotV = saturate(dot(normal, viewDir));
        NdotVClamped = max(NdotV, 1.0e-4);
    }

    // M25 clean sign atlas (flag 28): one word or logo per cell, clamped UVs,
    // mipmapped and anisotropic, with restrained night emissive so text stays
    // readable instead of blooming into a white blob.
    if (materialFlag > 27.5 && materialFlag < 28.5) {
        constexpr sampler signSampler(coord::normalized, filter::linear, mip_filter::linear, address::clamp_to_edge, max_anisotropy(8));
        float4 sprite = m25SignAtlas.sample(signSampler, in.uv);
        float wear = fbmNoise(in.worldPosition.xz * 1.1 + in.worldPosition.y * 0.7);
        baseColor = sprite.rgb * in.color;
        baseColor *= 0.94 + 0.06 * wear;
        metallic = 0.02;
        roughness = 0.58;
        ao = 1.0;
        emissiveStrength = max(in.params.z, 0.0) * 0.55;
        // M26: readable sign glow at night without white clipping.
        float m26SignGate = smoothstep(0.08, 0.42, night);
        baseColor += sprite.rgb * in.color * (0.10 + 0.22 * m26SignGate);
        emissiveStrength = min(emissiveStrength + 0.22 * m26SignGate, 1.05);
        NdotV = saturate(dot(normal, viewDir));
        NdotVClamped = max(NdotV, 1.0e-4);
    }

    // M15 atlas PNG surfaces (flag 20): shop signs, billboards, posters,
    // street signs, road markings, plates, vending and ATM fronts. UVs are
    // already inside the cell rect; wear and dirt break up repetition.
    if (materialFlag > 19.5 && materialFlag < 20.5) {
        constexpr sampler atlasSampler(coord::normalized, filter::linear, mip_filter::linear, address::clamp_to_edge, max_anisotropy(8));
        float4 sprite = worldAtlas.sample(atlasSampler, in.uv);
        float wear = fbmNoise(in.worldPosition.xz * 1.35 + float2(in.worldPosition.y * 0.7, 3.1));
        float grime = smoothstep(0.50, 0.92, fbmNoise(in.worldPosition.xz * 3.7 + in.worldPosition.y * 1.9));
        baseColor = sprite.rgb * in.color;
        baseColor *= 0.84 + 0.26 * wear;
        baseColor *= 1.0 - 0.16 * grime;
        metallic = 0.04;
        roughness = clamp(roughness * 0.90 + 0.12 * grime + (wear - 0.5) * 0.14, 0.18, 0.95);
        // M21 atlas PBR: normal, roughness and emissive maps share the atlas UVs.
        float4 atlasNR = m21AtlasNormalRough.sample(atlasSampler, in.uv);
        float3 atlasN = atlasNR.xyz * 2.0 - 1.0;
        float3 atlasGlow = m21AtlasEmissive.sample(atlasSampler, in.uv).rgb;
        float3 atlasORM = m23AtlasORM.sample(atlasSampler, in.uv).rgb;
        normal = normalize(normal + float3(atlasN.x, 0.0, atlasN.y) * 0.50);
        ao = atlasORM.r;
        metallic = mix(0.04, atlasORM.b, 0.50);
        roughness = clamp(mix(roughness, atlasORM.g, 0.60) + 0.10 * grime, 0.12, 0.95);
        float signEmissive = min(max(in.params.z, 0.0), 0.85);
        if (signEmissive > 0.02) {
            float gate = smoothstep(0.08, 0.42, night);
            baseColor += sprite.rgb * signEmissive * (0.14 + 0.72 * gate);
            baseColor += atlasGlow * signEmissive * (0.20 + 0.80 * gate) * 0.90;
        }
        NdotV = saturate(dot(normal, viewDir));
        NdotVClamped = max(NdotV, 1.0e-4);
    }

    // M22 original city life prop atlas (flag 22): palm bark/fronds, bench
    // wood, bin metal, bollard stripe, lamp metal, shore foam and the
    // MARISOL BEACH lifeguard sign. UVs already sit inside one atlas cell.
    if (materialFlag > 21.5 && materialFlag < 22.5) {
        constexpr sampler m22Sampler(coord::normalized, filter::linear, mip_filter::linear, address::clamp_to_edge, max_anisotropy(8));
        float4 sprite = m22PropsAtlas.sample(m22Sampler, in.uv);
        float wear = fbmNoise(in.worldPosition.xz * 1.9 + float2(in.worldPosition.y * 0.8, 5.3));
        float3 pN = m23PropsNormal.sample(m22Sampler, in.uv).rgb * 2.0 - 1.0;
        float3 pORM = m23PropsORM.sample(m22Sampler, in.uv).rgb;
        M23Frame pf = m23CotangentFrame(normal, in.worldPosition, in.uv);
        // Plain M22 primitives (lamps, sea wall, benches) carry uv = 0 and
        // keep their flat PBR shading; only atlas panels sample the atlas.
        float atlasMask = step(0.0005, in.uv.x + in.uv.y);
        baseColor = mix(baseColor, sprite.rgb * in.color, atlasMask);
        baseColor *= 0.92 + 0.12 * wear * atlasMask;
        normal = normalize(normal + (pf.t * pN.x + pf.b * pN.y) * m23.pbrParams.z * 0.35 * atlasMask);
        ao = mix(1.0, pORM.r, atlasMask);
        metallic = mix(metallic, pORM.b, atlasMask);
        roughness = clamp(mix(roughness, pORM.g, atlasMask * 0.60) + (wear - 0.5) * 0.04 * atlasMask, 0.08, 1.0);
        float propGlow = min(max(in.params.z, 0.0), 0.80);
        if (propGlow > 0.02) {
            float gate = smoothstep(0.08, 0.42, night);
            baseColor += mix(float3(0.0), sprite.rgb * in.color, atlasMask) * propGlow * (0.18 + 0.82 * gate);
        }
        NdotV = saturate(dot(normal, viewDir));
        NdotVClamped = max(NdotV, 1.0e-4);
    }

    // M5 surface materials: weathered stucco (5), concrete (6), stone (7),
    // glass (8, untouched), foliage (9, untouched), sidewalk tiles (10),
    // sand (11) and promenade paving (12).
    if (materialFlag > 4.5 && materialFlag < 12.5) {
        float3 wp = in.worldPosition;
        if (materialFlag < 5.5) {
            float vertical = fbmNoise(float2(wp.x * 1.7 + wp.z * 1.7, wp.y * 0.22));
            float grain = fbmNoise(float2(wp.x * 5.3 + wp.z * 2.1, wp.y * 4.7));
            float streak = fbmNoise(float2((wp.x + wp.z) * 1.9, wp.y * 0.35 + 5.0));
            float stain = smoothstep(0.48, 0.78, streak) * smoothstep(0.40, 0.95, grain);
            baseColor *= 0.84 + 0.30 * vertical + 0.12 * grain;
            baseColor *= 1.0 - 0.30 * stain;
            roughness = clamp(roughness + (grain - 0.5) * 0.22 + 0.10, 0.20, 1.0);
        } else if (materialFlag < 6.5) {
            float mottle = fbmNoise(float2(wp.x * 2.3 + wp.z * 1.7, wp.y * 2.9));
            float seam = smoothstep(0.03, 0.0, abs(fract(wp.y * 0.36 + 0.15) - 0.5) - 0.015);
            baseColor *= 0.86 + 0.24 * mottle;
            baseColor *= 1.0 - 0.20 * (1.0 - seam);
            roughness = clamp(roughness + (mottle - 0.5) * 0.18, 0.18, 1.0);
        } else if (materialFlag < 7.5) {
            float speck = hash21(floor(wp.xz * 9.0 + wp.y * 3.0));
            float course = smoothstep(0.035, 0.0, abs(fract(wp.y * 0.30) - 0.5));
            baseColor *= 0.88 + 0.20 * speck + 0.06 * fbmNoise(wp.xz * 1.3 + wp.y);
            baseColor *= 1.0 - 0.14 * (1.0 - course);
            roughness = clamp(roughness + (speck - 0.5) * 0.12, 0.18, 0.95);
        } else if (materialFlag > 9.5 && materialFlag < 10.5) {
            // M36: larger, calmer concrete slabs with softer joints.
            float2 tile = wp.xz / 1.75;
            float2 cell = floor(tile);
            float2 f = fract(tile);
            float2 edge = min(f, 1.0 - f);
            float joint = smoothstep(0.0, 0.030, min(edge.x, edge.y));
            float tone = hash21(cell + float2(3.1, 7.7));
            float m25Warm = fbmNoise(wp.xz * 0.55 + float2(1.7, 4.3));
            // M26: stains, repair patches and deeper expansion joints.
            // M27: warm grey concrete with fine aggregate, soft stains and
            // subtle joints instead of high-contrast tile checkerboards.
            float m26Stain = smoothstep(0.55, 0.85, fbmNoise(wp.xz * 0.90 + float2(7.0, 2.0)));
            float m26Patch = smoothstep(0.62, 0.70, fbmNoise(wp.xz * 0.35 + float2(11.0, 5.0)));
            float m27Aggregate = fbmNoise(wp.xz * 11.0 + float2(2.3, 8.1));
            float m27Joint = smoothstep(0.012, 0.0, min(edge.x, edge.y) * 1.35);
            // M21 sidewalk PBR: worn slabs, cracks and stains.
            constexpr sampler m21WalkSampler(coord::normalized, filter::linear, mip_filter::linear, address::repeat, max_anisotropy(8));
            float2 walkUV = wp.xz * 0.50;
            float3 walkAlbedo = m21SidewalkAlbedo.sample(m21WalkSampler, walkUV).rgb;
            float4 walkNR = m21SidewalkNormalRough.sample(m21WalkSampler, walkUV);
            float3 walkN = walkNR.xyz * 2.0 - 1.0;
            float3 walkORM = m23SidewalkORM.sample(m21WalkSampler, walkUV).rgb;
            // M35 rebuilt concrete sidewalk: pale warm-grey slabs from the
            // packed concrete set with fine aggregate, low-contrast stains
            // and slim expansion joints instead of a dark tile checkerboard.
            // M36: darker warm-grey concrete, thin joints, low normal relief.
            baseColor = mix(baseColor, walkAlbedo * float3(0.62, 0.59, 0.54), 0.88);
            baseColor *= (0.93 + 0.07 * tone) * (0.992 + 0.008 * joint);
            baseColor *= 0.95 + 0.05 * m27Aggregate + 0.05 * m25Warm;
            baseColor *= 1.0 - 0.035 * m26Stain - 0.012 * m27Joint;
            baseColor *= mix(1.0, 0.95, m26Patch);
            normal = normalize(normal + float3(walkN.x, 0.0, walkN.y) * m23.pbrParams.y * 0.10);
            ao = mix(1.0, walkORM.r, 0.75);
            metallic = walkORM.b * 0.5;
            roughness = clamp(mix(walkORM.g, 0.84, 0.35) + (tone - 0.5) * 0.06, 0.48, 0.95);
        } else if (materialFlag > 10.5 && materialFlag < 11.5) {
            // M26: dune undulation, footprints, ripples and a dark wet band
            // along the shoreline. M27: smooth fine-grained sand with soft
            // colour drift, no hard banding, no grain sparkle, fewer ripple
            // lines, and a glossy wet-sand band that follows the same wavy
            // waterline as the ocean foam. M28: the wet band follows the exact
            // M28ShoreRules curve and the sand is smooth with no atlas stripes.
            float dune = fbmNoise(wp.xz * 0.14 + float2(3.1, 7.7));
            float drift = fbmNoise(wp.xz * 0.045 + float2(9.4, 1.3));
            float ripple = fbmNoise(wp.xz * 0.42 + float2(dune * 2.3, 1.9)) * 2.0 - 1.0;
            float grain = fbmNoise(wp.xz * 7.0 + wp.y * 2.0) * 2.0 - 1.0;
            float footprint = smoothstep(0.76, 0.84, fbmNoise(wp.xz * 1.50 + float2(13.0, 4.0)));
            float m28SandChunkCx = -525.0 + 150.0 * floor((wp.x + 600.0) / 150.0);
            float m28SandLocalX = wp.x - m28SandChunkCx;
            float m28SandPhase = m28SandLocalX * 0.041887902;
            float m28SandShoreOff = 3.2 * sin(m28SandPhase + 0.35) + 1.6 * sin(2.0 * m28SandPhase + 1.9);
            float m28SandShoreZ = -552.0 + m28SandShoreOff;
            // M28: the wet band is a narrow strip 0...2 m landward of the
            // curved waterline, so dry sand stays pale and the edge reads dark.
            float wetDist = wp.z - m28SandShoreZ;
            float wetBand = 1.0 - smoothstep(1.3, 2.4, wetDist);
            float dryTint = smoothstep(1.8, 2.6, wetDist);
            baseColor = mix(baseColor, float3(0.72, 0.62, 0.45), 0.58);
            baseColor *= 0.95 + 0.07 * drift + 0.015 * ripple + 0.010 * grain;
            baseColor *= 0.97 + 0.05 * dune;
            baseColor *= 1.0 - 0.07 * footprint;
            baseColor *= 1.0 - 0.05 * dryTint;
            baseColor = mix(baseColor, baseColor * float3(0.56, 0.52, 0.46), wetBand * 0.82);
            baseColor = mix(baseColor, float3(0.31, 0.27, 0.205), wetBand * 0.30);
            roughness = clamp(mix(roughness, 0.22, wetBand * 0.85), 0.12, 1.0);
            normal = normalize(normal + float3((fbmNoise(wp.xz * 0.65 + 1.0) - 0.5) * 0.09, 0.0, (fbmNoise(wp.xz * 0.65 + 5.0) - 0.5) * 0.09) * (1.0 - wetBand * 0.7));
        } else if (materialFlag > 11.5) {
            // M36: wider promenade slabs with softer joints.
            float2 tile = wp.xz / 2.8;
            float2 cell = floor(tile);
            float2 f = fract(tile);
            float2 edge = min(f, 1.0 - f);
            float joint = smoothstep(0.0, 0.034, min(edge.x, edge.y));
            float tone = hash21(cell + float2(11.3, 5.9));
            // M21 promenade PBR: same worn concrete set at a wider scale.
            constexpr sampler m21PromSampler(coord::normalized, filter::linear, mip_filter::linear, address::repeat, max_anisotropy(8));
            float2 promUV = wp.xz * 0.35;
            float3 promAlbedo = m21SidewalkAlbedo.sample(m21PromSampler, promUV).rgb;
            float4 promNR = m21SidewalkNormalRough.sample(m21PromSampler, promUV);
            float3 promN = promNR.xyz * 2.0 - 1.0;
            float3 promORM = m23SidewalkORM.sample(m21PromSampler, promUV).rgb;
            // M35 rebuilt promenade: the same pale concrete set at a wider
            // slab scale with soft joints and gentle tone drift.
            // M36: darker warm concrete, soft joints and gentle relief.
            baseColor = mix(baseColor, promAlbedo * float3(0.62, 0.59, 0.55), 0.86);
            baseColor *= (0.94 + 0.06 * tone) * (0.992 + 0.008 * joint);
            baseColor *= 0.94 + 0.06 * fbmNoise(wp.xz * 7.0 + 3.0) + 0.03 * fbmNoise(wp.xz * 0.9);
            normal = normalize(normal + float3(promN.x, 0.0, promN.y) * m23.pbrParams.y * 0.11);
            ao = mix(1.0, promORM.r, 0.75);
            metallic = promORM.b * 0.5;
            roughness = clamp(mix(promORM.g, 0.84, 0.30) + (tone - 0.5) * 0.06, 0.48, 0.95);
        }
        NdotV = saturate(dot(normal, viewDir));
        NdotVClamped = max(NdotV, 1.0e-4);
    }

    // M23 world material atlas: neutral stucco, concrete, stone, wood, metal,
    // roof tile, asphalt, sand, palm bark/frond, fabric, leather and trim.
    // Triplanar projection keeps UVs stable on every building and prop.
    int wcell = -1;
    if (materialFlag > 4.5 && materialFlag < 5.5) {
        wcell = 0;
    } else if (materialFlag > 5.5 && materialFlag < 6.5) {
        wcell = 2;
    } else if (materialFlag > 6.5 && materialFlag < 7.5) {
        wcell = 3;
    } else if (materialFlag > 8.5 && materialFlag < 9.5) {
        wcell = 12;
    } else if (materialFlag < 0.5 && metallic <= 0.25 && !(metallic < 0.12 && roughness > 0.55) && in.params.z < 0.05) {
        // M25: flag 19 metal props skip the world atlas so no bolt grid or
        // texel speckle lands on poles, railings and AC units.
        // M24: emissive lamps, neon pools and lit windows never sample the
        // world atlas; only plain painted surfaces use the trim cell.
        wcell = 15;
    }
    if (wcell >= 0) {
        float3 an = abs(normal);
        float2 wuv;
        float3 T;
        float3 B;
        if (an.y >= an.x && an.y >= an.z) {
            wuv = in.worldPosition.xz;
            T = float3(1.0, 0.0, 0.0);
            B = float3(0.0, 0.0, 1.0);
        } else if (an.x >= an.z) {
            wuv = in.worldPosition.zy;
            T = float3(0.0, 0.0, 1.0);
            B = float3(0.0, 1.0, 0.0);
        } else {
            wuv = in.worldPosition.xy;
            T = float3(1.0, 0.0, 0.0);
            B = float3(0.0, 1.0, 0.0);
        }
        float2 cellOrigin = float2(float(wcell % 4), float(wcell / 4)) * 0.25;
        float2 wuv2 = fract(wuv * m23.materialParams.z) * 0.25 + cellOrigin;
        float3 wAlb = m23WorldAlbedo.sample(m23RepeatSampler, wuv2).rgb;
        float3 wN = m23WorldNormal.sample(m23RepeatSampler, wuv2).rgb * 2.0 - 1.0;
        float3 wORM = m23WorldORM.sample(m23RepeatSampler, wuv2).rgb;
        // M25: lower normal and albedo strength keeps concrete and stone calm.
        baseColor = mix(baseColor, wAlb * (0.50 + 0.44 * in.color), 0.55);
        normal = normalize(normal + T * wN.x * 0.20 + B * wN.y * 0.20);
        ao = wORM.r;
        roughness = clamp(mix(roughness, wORM.g, 0.50), 0.08, 1.0);
        metallic = wORM.b;
        NdotV = saturate(dot(normal, viewDir));
        NdotVClamped = max(NdotV, 1.0e-4);
    }

    // M24 facades: grime and darker tone near the pavement.
    if (materialFlag > 4.5 && materialFlag < 7.5) {
        float3 wp = in.worldPosition;
        float m24GroundGrime = mix(0.62, 1.0, smoothstep(0.0, 0.85, wp.y - 0.16));
        baseColor *= m24GroundGrime;
        float m24Streak = fbmNoise(float2((wp.x + wp.z) * 2.6, wp.y * 0.30 + 7.0));
        baseColor *= 0.90 + 0.14 * m24Streak;
        // M24: bring the pastel wall palette down to a rich mid tone.
        baseColor *= 0.74;
    }

    // M24 courtyard lawn (flag 23): soft green grass, never the world atlas.
    if (materialFlag > 22.5 && materialFlag < 23.5) {
        float3 wp = in.worldPosition;
        float blade = fbmNoise(wp.xz * 3.1 + float2(wp.y * 0.7, 1.3));
        float patch = fbmNoise(wp.xz * 0.42 + float2(5.1, 2.7));
        baseColor = mix(float3(0.055, 0.16, 0.055), float3(0.11, 0.25, 0.075), saturate(patch * 0.7 + blade * 0.5));
        baseColor *= 0.86 + 0.26 * blade;
        roughness = clamp(0.86 + (blade - 0.5) * 0.16, 0.6, 1.0);
        metallic = 0.0;
        ao = 1.0;
        NdotV = saturate(dot(normal, viewDir));
        NdotVClamped = max(NdotV, 1.0e-4);
    }

    // M9 realistic glass (8): tinted, grimy and strongly reflective through
    // the wet reflection mask. Transparency is faked by the dark tint.
    // M35 clear lens on Low: pale clean lens with a high environment sheen,
    // opaque for the legacy tier. Medium/High draw the same lens with alpha.
    if (m35Lens > 0.5) {
        baseColor = mix(baseColor, float3(0.48, 0.56, 0.64), 0.55);
        metallic = 0.0;
        roughness = 0.06;
        normal = normalize(normal + float3(detailNx, 0.0, detailNy) * 0.006);
        wetness = postReflect * 0.45;
        glassAmount = 0.85;
        NdotV = saturate(dot(normal, viewDir));
        NdotVClamped = max(NdotV, 1.0e-4);
    }
    // M30: flag 8 is city/storefront glass and flag 30 is car glass; both use
    // the clean reflective glass branch and no detail speckle.
    if ((materialFlag > 7.5 && materialFlag < 8.5) || (materialFlag > 29.5 && materialFlag < 30.5)
        || (materialFlag > 31.5 && materialFlag < 32.5)) {
        float grime = detailDirt;
        if (in.params.z > 0.02) {
            // M24 lit window, headlight or taillight lens: keep the warm
            // interior colour so the night emissive pass glows and blooms
            // instead of turning dark blue.
            baseColor *= 0.92 + 0.16 * grime;
            metallic = 0.0;
            roughness = 0.20;
            normal = normalize(normal + float3(detailNx, 0.0, detailNy) * 0.02);
            wetness = postReflect * 0.45;
            glassAmount = 0.35;
        } else {
            // M30 clean glass: dark smooth tint, flat normal, no speckle.
            baseColor = float3(0.014, 0.025, 0.036);
            metallic = 0.0;
            roughness = 0.05;
            wetness = postReflect * 0.70;
            glassAmount = 1.0;
            clearcoat = 0.0;
        }
        NdotV = saturate(dot(normal, viewDir));
        NdotVClamped = max(NdotV, 1.0e-4);
    }

    // M9 neon tube (17): hot emissive core that lights up at night and glows
    // harder in rain (M17).
    if (materialFlag > 16.5 && materialFlag < 17.5) {
        emissiveStrength *= (0.70 + 0.55 * night + 0.25 * frame.weatherParams.w) * mix(1.0, m17Glow, 0.90);
        baseColor = mix(baseColor, float3(1.0, 0.72, 0.82), 0.22);
    }

    // M9 decals (18): road paint and grime that darken and sheen when wet.
    if (materialFlag > 17.5 && materialFlag < 18.5) {
        // M35 rebuilt lane paint: worn thermoplastic from the packed wear
        // mask, chipped edges and matte damp sheen. No global darkening.
        constexpr sampler m21PaintWearSampler(coord::normalized, filter::linear, mip_filter::linear, address::repeat);
        float4 paintWear = m21RoadNormalRough.sample(m21PaintWearSampler, in.worldPosition.xz * 0.16);
        float3 paintORM = m23RoadORM.sample(m21PaintWearSampler, in.worldPosition.xz * 0.12).rgb;
        float paintMask = saturate(0.60 + 0.40 * paintWear.a);
        ao = mix(1.0, paintORM.r, 0.80);
        wetness = postReflect * saturate(weatherWet * 0.40 + 0.04);
        roughness = clamp(mix(paintORM.g, 0.34, saturate(weatherWet * 0.65)) + (detailRough - 0.5) * 0.16 + (paintWear.b - 0.5) * 0.14, 0.20, 0.95);
        baseColor *= mix(1.0, 0.84, weatherWet);
        baseColor *= 0.94 + 0.10 * detailDirt;
        baseColor *= mix(0.70, 1.0, paintMask);
    }

    // M9 metal (19): AC units, railings, poles, bins and wiper arms.
    if (materialFlag > 18.5 && materialFlag < 19.5) {
        metallic = max(metallic, 0.55);
        roughness = clamp(roughness + (detailRough - 0.5) * 0.12 + (1.0 - weatherWet) * 0.05, 0.08, 0.95);
        wetness = max(wetness, postReflect * saturate(weatherWet * 0.48));
    }

    // Rain wets upward-facing painted surfaces (car roofs, hoods, awnings).
    if (materialFlag < 0.5 && normal.y > 0.25) {
        float topWet = saturate(weatherWet * normal.y);
        roughness = mix(roughness, 0.075, topWet * 0.50);
        baseColor *= mix(1.0, 0.78, topWet);
        wetness = max(wetness, postReflect * topWet * 0.32);
        clearcoat = saturate((metallic - 0.22) * 2.6) * saturate(1.0 - roughness * 2.2);
    } else if (materialFlag < 0.5) {
        clearcoat = saturate((metallic - 0.22) * 2.6) * saturate(1.0 - roughness * 2.2);
    }

    // M21 car paint: clearcoat layer plus a flake normal/roughness map.
    // M25: gate the flake map to mid-metallic paint so chrome and trim do not sparkle.
    float m36CarGlass = (materialFlag > 31.5 && materialFlag < 32.5) ? 1.0 : 0.0;
    float m35PaintMask = 0.0;
    if (materialFlag < 0.5 && metallic > 0.25 && metallic < 0.78) {
        m35PaintMask = 1.0;
        constexpr sampler m21PaintSampler(coord::normalized, filter::linear, mip_filter::linear, address::repeat, max_anisotropy(8));
        float2 paintUV = float2(in.worldPosition.x + in.worldPosition.z * 0.37,
                                in.worldPosition.y * 0.65 + in.worldPosition.z * 0.21) * 0.35;
        float4 paintNR = m21CarPaintNormalRough.sample(m21PaintSampler, paintUV);
        float3 paintN = paintNR.xyz * 2.0 - 1.0;
        float3 carORM = m23CarPaintORM.sample(m21PaintSampler, paintUV).rgb;
        // M30: stronger clearcoat layer, smoother gloss and finer flake.
        // M25: flake stays faint so paint reads as smooth clearcoat, not sparkle.
        // M31: flatter paint normal and a calmer clearcoat layer keep panel
        // reflections even and remove dark blobby patches.
        normal = normalize(normal + float3(paintN.x, 0.0, paintN.y) * 0.004 * metallic);
        ao = carORM.r;
        metallic = carORM.b;
        roughness = clamp(mix(roughness, max(carORM.g, 0.16), 0.18), 0.12, 1.0);
        clearcoat = min(clearcoat * 1.02 + 0.04 + 0.04 * metallic, 1.0);
        baseColor *= 1.02;
    }
    // M15 tyres and dark rubber: visible tread grain and road dust, never flat.
    if (materialFlag < 0.5 && metallic < 0.12 && roughness > 0.55) {
        float tread = 0.5 + 0.5 * sin((in.worldPosition.y + in.worldPosition.z * 0.8) * 170.0
                                       + in.worldPosition.x * 85.0);
        float dust = fbmNoise(in.worldPosition.xz * 2.4 + float2(in.worldPosition.y * 1.7, 5.2));
        baseColor *= 0.86 + 0.15 * tread;
        baseColor = mix(baseColor, float3(0.15, 0.125, 0.095), dust * 0.16);
        roughness = clamp(roughness - 0.05 + 0.09 * (1.0 - tread), 0.35, 1.0);
    }

    // M24 contact AO: vertical surfaces darken near the ground so walls,
    // props, cars and characters sit firmly on the pavement.
    if (normal.y < 0.8) {
        float m24Contact = saturate(m23.contactParams.x);
        float m24BaseAO = mix(1.0 - 0.42 * m24Contact, 1.0, smoothstep(0.0, 0.80, in.worldPosition.y - 0.05));
        ao *= m24BaseAO;
    }

    float3 keyDir = normalize(frame.keyLightDirection.xyz);
    float3 sunDir = normalize(frame.sunDirection.xyz);

    ShadowSample shadow = sampleShadowCascades(frame, in.worldPosition, normal, keyDir, shadow0, shadow1, shadow2);
    // M33 pass 7: soft smoke never receives shadow-map ripples.
    shadow.visibility = mix(shadow.visibility, 1.0, m33Smoke);
    // M28: soft night shadows. Floor the visibility so shadows become gentle
    // tonal falloff instead of hard diagonal wedges at night.
    float m28NightMask = smoothstep(0.10, 0.45, night);
    float m28ShadowFloor = mix(1.0, 0.42, m28NightMask);
    shadow.visibility = mix(m28ShadowFloor, 1.0, shadow.visibility);

    float debugView = frame.fogParams.z;
    if (debugView > 0.5 && debugView < 1.5) {
        // Shadow debug view: red, green, blue = near, middle, far cascade,
        // shaded by the PCF visibility factor.
        float3 tint = float3(0.36, 0.52, 1.0);
        if (shadow.cascade == 0u) {
            tint = float3(1.0, 0.32, 0.28);
        } else if (shadow.cascade == 1u) {
            tint = float3(0.32, 0.95, 0.48);
        }
        float shade = 0.22 + 0.78 * shadow.visibility;
        SceneOut debugOut;
        debugOut.color = float4(tint * shade, 0.0);
        debugOut.indirect = float4(0.0);
        debugOut.mask = float4(0.0);
        return debugOut;
    }

    float3 F0 = mix(float3(0.04), baseColor, metallic);
    float3 diffuseColor = baseColor * (1.0 - metallic);

    // M21 golden-hour key warmth and stronger shadow contrast.
    float3 m21KeyColor = frame.keyLightColor.rgb * mix(float3(1.0), float3(1.14, 1.02, 0.86), m21Golden * 0.55);
    float m21ShadowContrast = 1.0 + 0.10 * m21Golden;

    // Direct key light and sunset rim light are shadowed. Emissive and ambient
    // stay unshadowed so neon still glows at night.
    float3 direct = evaluateDirectLight(
        normal, viewDir, F0, diffuseColor, roughness, NdotVClamped,
        keyDir, m21KeyColor
    );
    direct += evaluateDirectLight(
        normal, viewDir, F0, diffuseColor, roughness, NdotVClamped,
        sunDir, frame.rimLightColor.rgb
    );
    direct *= shadow.visibility * m21ShadowContrast;
    // M36: night paint keeps a soft key sheen instead of hot rim streaks.
    float m36PaintNight = m35PaintMask * saturate(frame.cycleParams.x);
    direct *= mix(1.0, 0.84, m36PaintNight);
    if (clearcoat > 0.001) {
        // M30: tighter clearcoat highlight so paint reads glossy, not plastic.
        // M30 history marker: clearcoat * m21ShadowContrast * 1.12
        // M31: softer highlight spread so paint stays satin, not mirror-wet.
        float ccRough = 0.085;
        float3 ccF0 = float3(0.038);
        float3 ccDirect = evaluateDirectLight(
            normal, viewDir, ccF0, float3(0.0), ccRough, NdotVClamped, keyDir, m21KeyColor
        );
        ccDirect += evaluateDirectLight(
            normal, viewDir, ccF0, float3(0.0), ccRough, NdotVClamped, sunDir, frame.rimLightColor.rgb
        );
        // M35: damp the razor clearcoat highlight after dark so street lamps
        // draw a soft sheen, not thin pink/white streaks across pillars.
        // M37: keep a readable clearcoat glint at night without hot streaks.
        float ccNight = 1.0 - 0.78 * saturate(frame.cycleParams.x);
        direct += ccDirect * shadow.visibility * clearcoat * m21ShadowContrast * 0.84 * ccNight;
    }

    // M23 split-sum image-based lighting from the runtime sky cubemap.
    float envEnabled = saturate(m23.envParams.w);
    float envMip = max(m23.envParams.y - 1.0, 0.0);
    float3 N = normal;
    float3 R = reflect(-viewDir, N);
    float3 irradiance = m23Environment.sample(m23EnvSampler, N, level(envMip)).rgb;
    float3 prefiltered = m23Environment.sample(m23EnvSampler, R, level(roughness * envMip)).rgb;
    float2 envBRDF = m23EnvBRDF(F0, roughness, NdotV);
    // M35: damp the sharp night cubemap reflection on car paint so neon
    // signs do not draw thin pink/white lines along shoulders and pillars.
    float3 specularIBL = prefiltered * (F0 * envBRDF.x + envBRDF.y) * mix(1.0, 0.28, night * m35PaintMask);
    float3 diffuseIBL = irradiance * diffuseColor;
    float3 indirect = (diffuseIBL + specularIBL) * m23.envParams.x * envEnabled;

    // Small hemisphere fill keeps shadowed sides readable if capture is off.
    float hemisphere = N.y * 0.5 + 0.5;
    float3 fill = mix(frame.groundAmbient.rgb, frame.skyAmbient.rgb, hemisphere) * diffuseColor * 0.30;
    indirect += fill * (1.0 - 0.65 * envEnabled);
    // M26 history marker: float3(0.16, 0.24, 0.46) cool blue night ambient.
    // M26 cool blue night ambient: stronger than M24 so unlit facades, props
    // and pedestrians stay readable against the night sky. Keep in lockstep
    // with M26MaterialRules.nightAmbient and nightAmbientStrength.
    float m24NightFill = smoothstep(0.12, 0.55, frame.cycleParams.x);
    // M28: higher cool blue night fill (0.26, 0.33, 0.54) * 1.24.
    float3 m26NightFill = float3(0.26, 0.33, 0.54) * diffuseColor * (0.60 + 0.40 * hemisphere) * 1.24;
    indirect += m26NightFill * m24NightFill;
    // M27 slight ambient lift at night: a touch more blue fill in the shadows
    // so unlit facades and pedestrians keep detail beside the lamp pools.
    indirect += float3(0.26, 0.33, 0.54) * diffuseColor * 0.08 * m24NightFill;
    // M25: warm street-lamp fill keeps pedestrians readable at night.
    float m25CharFill = (materialFlag > 12.5 && materialFlag < 16.5) ? 1.0 : 0.0;
    indirect += diffuseColor * float3(0.54, 0.44, 0.35) * 0.78 * m24NightFill * m25CharFill;
    // M28 warm radial lamp fill from the eight nearest pools (shared buffer
    // bound in the app renderer and snapshot harness). Characters get a
    // stronger lift so faces and clothes read under the street lights.
    if (m28PassMode < 0.5 && m28Lamps.params.x > 0.5 && m28Lamps.params.z > 0.001) {
        float m28LampRadius = max(m28Lamps.params.y, 0.5);
        float m28LampStrength = m28Lamps.params.z;
        float m28LampCharBoost = (materialFlag > 12.5 && materialFlag < 16.5) ? 1.75 : 1.0;
        float3 m28LampLight = float3(0.0);
        for (int li = 0; li < 8; ++li) {
            if (float(li) >= m28Lamps.params.x) { break; }
            float3 lampPos = m28Lamps.positions[li].xyz;
            float3 lampCol = m28Lamps.colors[li].rgb;
            float3 lampDelta = lampPos - in.worldPosition;
            float lampDist = length(lampDelta);
            float lampAtt = saturate(1.0 - lampDist / m28LampRadius);
            lampAtt = lampAtt * lampAtt * (3.0 - 2.0 * lampAtt);
            if (lampAtt <= 0.001) { continue; }
            float3 lampL = normalize(lampDelta + float3(0.0, 0.75, 0.0));
            float lampWrap = saturate(dot(normal, lampL) * 0.65 + 0.35);
            m28LampLight += lampCol * (lampAtt * lampWrap);
        }
        // M36: damp lamp diffuse and specular on night paint so red/blue
        // police lights and warm street lamps leave a soft sheen, not hot
        // glowing rim streaks, and drop the glint on car glass.
        float m36LampDiffuseScale = mix(1.0, 0.62, m36PaintNight);
        float m36LampSpecScale = mix(1.0, 0.16, m36PaintNight) * mix(1.0, 0.20, m36CarGlass);
        indirect += diffuseColor * m28LampLight * m28LampStrength * 0.78 * m28LampCharBoost * m36LampDiffuseScale;
        // Small warm specular glint on nearby painted or metallic surfaces.
        indirect += F0 * m28LampLight * m28LampStrength * 0.16 * (1.0 - roughness * 0.6) * m36LampSpecScale;
    }
    // M34 clustered dynamic lights: street lamps (warm), neon accents,
    // headlights and red/blue police lights from the 16-light table. Low mode
    // (clusterMode 0) keeps the legacy 8-lamp path only.
    if (m28PassMode < 0.5 && m34Lights.params.z > 0.5 && m34Lights.params.x > 0.5) {
        float3 m34Diff = float3(0.0);
        float3 m34Spec = float3(0.0);
        for (int li = 0; li < 16; ++li) {
            if (float(li) >= m34Lights.params.x) { break; }
            float4 lp = m34Lights.positions[li];
            float4 lc = m34Lights.colors[li];
            float radius = max(lp.w, 0.5);
            float3 delta = lp.xyz - in.worldPosition;
            float dist = length(delta);
            if (dist > radius) { continue; }
            float att = 1.0 - dist / radius;
            att = att * att * (3.0 - 2.0 * att);
            if (att < 0.002) { continue; }
            // M35 Phase 2: clustered local light shadow tiles (medium/high).
            if (m35Shadows.params[0].w > 0.5) {
                constexpr sampler m35ShadowSampler(coord::normalized, filter::linear, address::clamp_to_edge);
                for (int si = 0; si < 3; ++si) {
                    float4 sp = m35Shadows.params[si];
                    if (sp.w < 0.5 || int(sp.x + 0.5) != li) { continue; }
                    float4 sp4 = m35Shadows.matrices[si] * float4(in.worldPosition, 1.0);
                    if (sp4.w <= 0.0001) { continue; }
                    float3 sndc = sp4.xyz / sp4.w;
                    float2 suv = float2(sndc.x * 0.5 + 0.5, 0.5 - sndc.y * 0.5);
                    if (suv.x <= 0.0 || suv.x >= 1.0 || suv.y <= 0.0 || suv.y >= 1.0) { continue; }
                    float sd = 1.0;
                    if (si == 0) { sd = m35Shadow0.sample(m35ShadowSampler, suv); }
                    else if (si == 1) { sd = m35Shadow1.sample(m35ShadowSampler, suv); }
                    else { sd = m35Shadow2.sample(m35ShadowSampler, suv); }
                    if (sndc.z - sp.y > sd + 0.0015) {
                        att *= (1.0 - clamp(sp.z, 0.0, 1.0));
                    }
                }
            }
            float3 Ldir = delta / max(dist, 0.05);
            float NdotL = saturate(dot(normal, Ldir));
            float wrap = saturate(dot(normal, Ldir) * 0.55 + 0.45);
            float3 radiance = lc.rgb * (lc.w * att);
            m34Diff += radiance * wrap;
            // M35: clustered specular is gated to night and only reaches
            // smooth surfaces (roughness < 0.42). It is tightly capped so
            // pillars and paint never draw pink/white streaks.
            float m34NightSpec = smoothstep(0.30, 0.70, night);
            if (m34NightSpec > 0.01 && roughness < 0.34 && m35PaintMask < 0.5 && m36CarGlass < 0.5) {
                float3 H = normalize(Ldir + viewDir);
                float spec = pow(saturate(dot(normal, H)), max(roughness * 320.0, 96.0));
                m34Spec += radiance * spec * (1.0 - roughness * 0.7) * NdotL * m34NightSpec;
            }
        }
        m34Spec = min(m34Spec, float3(0.022));
        // Medium keeps the light diffuse; High adds a restrained specular
        // glint on wet paint, glass and metal.
        float m36LightPaintScale = mix(1.0, 0.72, m36PaintNight);
        direct += baseColor * m34Diff * (0.28 + 0.14 * m34High) * m36LightPaintScale;
        indirect += baseColor * m34Diff * 0.26 * m36LightPaintScale;
        if (m34High > 0.5) {
            indirect += F0 * m34Spec * 0.10;
        }
    }

    if (glassAmount > 0.001) {
        // M30: clean mirror-like glass reflection with a dark tint. The
        // smoother cubemap mip keeps reflections liquid, never grainy.
        // M30 history marker: glassFresnel * glassAmount * 1.75
        // M30 history marker: level(0.25 * envMip)
        // M31: lift the blue-grey sky reflection so windshields and side glass
        // read as glazing, not black panels.
        float glassFresnel = 0.09 + 0.91 * pow(1.0 - NdotV, 4.0);
        // M36: clean car glass reflects the sky through an up-vector and the
        // blurred top cubemap mip, so no star or window grid lands on panes.
        float3 m36GlassR = reflect(-viewDir, float3(0.0, 1.0, 0.0));
        float3 glassEnv = m23Environment.sample(m23EnvSampler, m36GlassR, level(envMip * 0.85)).rgb;
        float m36GlassGain = mix(1.24, 0.85, m36CarGlass);
        indirect += glassEnv * glassFresnel * glassAmount * m36GlassGain * (0.72 + 0.28 * wetness) * (1.0 + 0.10 * rainAmt);
    }
    if (clearcoat > 0.001) {
        // M30: broad, clean environment reflection over the clearcoat.
        // M30 history marker: coatEnv * coatFresnel * clearcoat * 1.05
        // M30 history marker: level(0.06 * envMip)
        // M31: blur the reflection and lower the grazing term so panel edges
        // and arch flares stop glowing pale blue.
        float coatFresnel = 0.035 + 0.22 * pow(1.0 - NdotV, 5.0);
        float3 coatEnv = m23Environment.sample(m23EnvSampler, R, level(0.32 * envMip)).rgb;
        // M35: clean single clearcoat layer only. The M34 procedural neon
        // band and city glow are removed so paint never draws moving streak
        // lines at night; real lamps, signs and environment supply glints.
        // M37: real clearcoat sky/lamp reflections stay visible after dark.
        float coatNight = 1.0 - 0.55 * saturate(frame.cycleParams.x);
        indirect += coatEnv * coatFresnel * clearcoat * 0.78 * coatNight;
    }

    // Neon belts, lamp lanterns, lit windows, and other emissive surfaces.
    // City lights and neon switch on at night and off in daylight.
    float emissiveGate = (materialFlag > 2.5 && materialFlag < 3.5)
        ? 1.0
        : ((materialFlag > 16.5 && materialFlag < 17.5)
            ? smoothstep(0.06, 0.36, frame.cycleParams.x)
            : ((materialFlag > 30.5 && materialFlag < 31.5)
                ? mix(0.80, 1.0, night)
                : smoothstep(0.12, 0.55, frame.cycleParams.x)));
    float m17EmissiveBoost = 1.0 + max(m17Glow - 1.0, 0.0) * (0.25 + 0.75 * night);
    float m21Glow = 1.0 + 0.35 * m21Night + 0.15 * m21Golden;
    float m21LampBoost = (materialFlag > 2.5 && materialFlag < 3.5) ? (1.0 + 0.45 * m21Night) : 1.0;
    float m21HeadlightBoost = (materialFlag < 0.5 && emissiveStrength > 5.0) ? (1.0 + 0.55 * m21Night) : 1.0;
    // M24 night bloom: lamps, neon, headlights, taillights, lit windows and
    // storefront glass glow harder after dark. Keep in lockstep with
    // M24LightingRules in M24Core.swift.
    float m24Night = smoothstep(0.10, 0.45, night);
    float m24Storefront = (materialFlag > 2.5 && materialFlag < 3.5 && emissiveStrength < 1.5) ? 1.0 : 0.0;
    float m24ShopSign = (materialFlag > 2.5 && materialFlag < 3.5 && emissiveStrength >= 1.5) ? 1.0 : 0.0;
    float m24LitWindow = (materialFlag > 7.5 && materialFlag < 8.5 && in.params.z > 0.02) ? 1.0 : 0.0;
    float m24LampBoost = (materialFlag < 0.5 && emissiveStrength > 5.0) ? (1.0 + 0.25 * m24Night) : 1.0;
    float m24NeonBoost = (materialFlag > 16.5 && materialFlag < 17.5) ? (1.0 - 0.40 * m24Night) : 1.0;
    float m24WindowBoost = 1.0 + 0.22 * m24Night * m24LitWindow;
    if (m24Storefront > 0.5) {
        // M26: warm shop interior glow, restrained so the glass and interior
        // silhouettes stay visible instead of clipping to white.
        baseColor = mix(baseColor, float3(1.0, 0.74, 0.44), 0.36 * m24Night);
        emissiveStrength *= 0.95 - 0.12 * m24Night;
    } else if (m24ShopSign > 0.5) {
        emissiveStrength *= 1.0 - 0.15 * m24Night;
    }
    emissiveStrength *= m21Glow * m21LampBoost * m21HeadlightBoost * m24LampBoost * m24NeonBoost * m24WindowBoost;
    // M26 emissive caps: storefronts, shop signs, lit windows, sign atlas and
    // lamps/headlights stay below white clip. Keep in lockstep with
    // M26MaterialRules.cappedEmissive.
    if (materialFlag > 2.5 && materialFlag < 3.5) {
        float m26Cap = (emissiveStrength >= 1.5) ? 1.05 : 0.78;
        emissiveStrength = min(emissiveStrength, m26Cap);
    } else if (materialFlag > 7.5 && materialFlag < 8.5) {
        emissiveStrength = min(emissiveStrength, 0.72);
    } else if (materialFlag > 27.5 && materialFlag < 28.5) {
        emissiveStrength = min(emissiveStrength, 1.05);
    } else if (materialFlag < 0.5 && emissiveStrength > 5.0) {
        emissiveStrength = min(emissiveStrength, 2.80);
        // M34 medium/high: red tail/brake lamps stay red-hot without a white
        // bloom blowout over the rear bodywork. Headlights keep full output.
        if (m34High > 0.5 && in.params.z < 9.0 && baseColor.r > baseColor.g * 1.8 + baseColor.b) {
            emissiveStrength = min(emissiveStrength, 1.08);
        }
    }
    if (m34High > 0.5 && materialFlag > 2.5 && materialFlag < 3.5) {
        // M34 medium/high: keep large shop signs and storefront glow readable
        // instead of washing out to a flat white wall at night.
        emissiveStrength = min(emissiveStrength, emissiveStrength >= 1.5 ? 0.78 : 0.64);
    }
    direct += baseColor * emissiveStrength * emissiveGate * m17EmissiveBoost;

    // M24: shaded facade sides sit darker than sunlit faces.
    if (materialFlag > 4.5 && materialFlag < 7.5) {
        float m24Facing = saturate(dot(normal, keyDir) * 0.5 + 0.5);
        indirect *= mix(0.72, 1.0, m24Facing);
    }

    // M24 height fog: thin aerial perspective that starts beyond the near
    // foreground so close surfaces stay crisp. Keep in lockstep with
    // M24FogRules in M24Core.swift.
    float fogDistance = length(toCamera);
    float heightAtten = exp(-max(in.worldPosition.y, 0.0) * frame.fogParams.x);
    float fogSpan = max(fogDistance - 28.0, 0.0);
    float fogFactor = saturate(1.0 - exp(-fogSpan * frame.fogColor.a * heightAtten));
    float3 fogCol = frame.fogColor.rgb;
    float sunScatter = pow(saturate(dot(-viewDir, sunDir)), 8.0) * 0.35;
    fogCol = mix(fogCol, frame.sunLowColor.rgb * 0.35, sunScatter * (1.0 - m21Night * 0.5));
    // M27 skyline haze: distant towers fade toward the horizon haze colour so
    // the backdrop has depth and separates from the near stepped towers.
    // M28: stronger haze band from 90 m to 440 m (0.68 day, 0.34 night).
    float3 m27HazeCol = mix(frame.hazeColor.rgb, frame.skyHorizonColor.rgb, 0.35);
    float m28HazeStrength = mix(0.68, 0.34, m21Night);
    float m28DistanceHaze = smoothstep(90.0, 440.0, fogDistance) * m28HazeStrength;
    fogCol = mix(fogCol, m27HazeCol, m28DistanceHaze);
    // M28: apply a direct aerial-perspective mix so the distant skyline reads
    // as soft blue-grey haze instead of crisp dark towers.
    direct = mix(direct, m27HazeCol, m28DistanceHaze * 0.85);
    indirect = mix(indirect, m27HazeCol, m28DistanceHaze * 0.85);
    direct = mix(direct, fogCol, fogFactor);
    indirect = mix(indirect, fogCol, fogFactor);

    // M24 debug views 5 and 6: environment reflections and fog factor.
    if (debugView > 4.5 && debugView < 5.5) {
        float envFresnel = 0.04 + 0.96 * pow(1.0 - NdotV, 5.0);
        float3 envDebug = prefiltered * envFresnel * 1.6 + irradiance * 0.15;
        SceneOut envOut;
        envOut.color = float4(max(envDebug, float3(0.0)), 0.0);
        envOut.indirect = float4(0.0);
        envOut.mask = float4(0.0);
        return envOut;
    }
    if (debugView > 5.5 && debugView < 6.5) {
        float3 fogDebug = mix(float3(0.04, 0.05, 0.08), float3(0.72, 0.82, 0.95), fogFactor);
        SceneOut fogOut;
        fogOut.color = float4(fogDebug, 0.0);
        fogOut.indirect = float4(0.0);
        fogOut.mask = float4(0.0);
        return fogOut;
    }

    // M19: the second colour attachment carries the reflection mask bits.
    // Bit 1 wet road/puddle, bit 2 ocean, bit 4 car clearcoat, bit 8 glass,
    // bit 16 key storefront (glass below 4.6 m). Alpha still carries wetness
    // for the reflection kernels and the legacy composite.
    uint maskBits = 0u;
    if (materialFlag > 0.5 && materialFlag < 1.5 && wetness > 0.01) {
        maskBits |= 1u;
    }
    if (materialFlag > 1.5 && materialFlag < 2.5 && wetness > 0.01) {
        maskBits |= 2u;
    }
    if (clearcoat > 0.01) {
        maskBits |= 4u;
    }
    if ((materialFlag > 7.5 && materialFlag < 8.5) || (materialFlag > 29.5 && materialFlag < 30.5)) {
        maskBits |= 8u;
        if (in.worldPosition.y < 4.6) {
            maskBits |= 16u;
        }
    }
    // M36: car glass skips the reflection composite, SSAO and SSGI.
    if (materialFlag > 31.5 && materialFlag < 32.5) {
        maskBits |= 64u;
    }
    // M33 pass 7: flag the soft smoke material so tone mapping skips SSAO on it.
    if (materialFlag > 30.5 && materialFlag < 31.5) {
        maskBits |= 32u;
    }
    SceneOut out;
    out.color = float4(max(direct, float3(0.0)), saturate(wetness));
    out.indirect = float4(max(indirect, float3(0.0)), 1.0);
    out.mask = float4(float(maskBits) / 255.0, 0.0, 0.0, 0.0);
    return out;
}

// MARK: - Rain particles

// Light rain: procedural streaks drawn as camera-facing quads around the
// camera. No vertex buffer is needed; the streak layout is generated here.
vertex RainOut rainVertex(uint vertexID [[vertex_id]],
                          constant FrameUniforms &frame [[buffer(0)]]) {
    constexpr uint verticesPerStreak = 6u;
    uint streak = vertexID / verticesPerStreak;
    uint corner = vertexID % verticesPerStreak;
    float fs = float(streak);
    float h1 = hash21(float2(fs * 1.37 + 3.1, fs * 0.73 + 7.7));
    float h2 = hash21(float2(fs * 2.11 + 11.3, fs * 1.91 + 5.9));
    float h3 = hash21(float2(fs * 0.57 + 19.1, fs * 3.13 + 2.3));

    float time = frame.misc.x;
    float boxSize = 44.0;
    float2 originXZ = frame.cameraPosition.xz + (float2(h1, h2) - 0.5) * boxSize;
    float yTop = 15.0;
    float fallSpeed = 10.5 + h3 * 4.0;
    float wrapped = h3 * yTop + time * fallSpeed;
    float y = yTop - (wrapped - floor(wrapped / yTop) * yTop);

    float3 fallDir = safeNormalize(float3(0.14 + h1 * 0.08, -1.0, 0.05 + h2 * 0.06), float3(0.0, -1.0, 0.0));
    float3 basePos = float3(originXZ.x, y, originXZ.y);
    float streakLength = 0.42 + h3 * 0.36;
    float streakWidth = 0.012 + h1 * 0.006;
    float3 rightVec = safeNormalize(
        cross(fallDir, float3(frame.cameraForward.x, 0.0, frame.cameraForward.z)),
        float3(1.0, 0.0, 0.0)
    );

    // Quad corners: BL, BR, TR, BL, TR, TL.
    float along = (corner == 2u || corner == 4u || corner == 5u) ? 1.0 : 0.0;
    float sideSign = (corner == 0u || corner == 3u || corner == 5u) ? -1.0 : 1.0;
    float3 worldPos = basePos + fallDir * (along * streakLength) + rightVec * (sideSign * streakWidth);

    RainOut out;
    out.position = frame.viewProjection * float4(worldPos, 1.0);
    out.uv = float2(sideSign * 0.5 + 0.5, along);
    return out;
}

fragment SceneOut rainFragment(RainOut in [[stage_in]],
                               constant FrameUniforms &frame [[buffer(0)]]) {
    float edge = smoothstep(0.0, 0.35, in.uv.y) * smoothstep(1.0, 0.55, in.uv.y);
    float rainStrength = saturate(frame.weatherParams.x);
    float a = edge * 0.30 * rainStrength;
    // Additive blend; alpha and the M19 mask attachment are blended with
    // zero/one so the scene wetness and reflection mask stay unchanged.
    SceneOut out;
    out.color = float4(float3(0.55, 0.68, 0.88) * a, 0.0);
    out.indirect = float4(0.0);
    out.mask = float4(0.0);
    return out;
}

// M9 tyre spray: additive soft puff drawn through the city instance shader.
fragment SceneOut sprayFragment(MeshOut in [[stage_in]],
                                constant FrameUniforms &frame [[buffer(0)]]) {
    float3 n = normalize(in.worldNormal);
    float3 toCam = frame.cameraPosition.xyz - in.worldPosition;
    float3 v = toCam / max(length(toCam), 1.0e-5);
    float facing = saturate(dot(n, v));
    float wet = saturate(frame.weatherParams.y);
    float rainAmt = saturate(frame.weatherParams.x);
    float a = facing * facing * (0.06 + 0.12 * wet) * (0.25 + 0.75 * rainAmt);
    SceneOut out;
    out.color = float4(in.color * a, 0.0);
    out.indirect = float4(0.0);
    out.mask = float4(0.0);
    return out;
}

// MARK: - SSAO

static float3 unprojectView(float2 uv,
                            float depth,
                            float4x4 invProjection) {
    float2 ndc = float2(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0);
    float4 view = invProjection * float4(ndc, depth, 1.0);
    return view.xyz / max(abs(view.w), 1.0e-6) * (view.w < 0.0 ? -1.0 : 1.0);
}

kernel void ssaoKernel(texture2d<float, access::sample> depthTex [[texture(0)]],
                       texture2d<float, access::write> outTexture [[texture(1)]],
                       constant SSAOUniforms &u [[buffer(0)]],
                       uint2 gid [[thread_position_in_grid]]) {
    uint aoWidth = uint(u.params1.z);
    uint aoHeight = uint(u.params1.w);
    if (gid.x >= aoWidth || gid.y >= aoHeight) {
        return;
    }

    float2 aoSize = float2(float(aoWidth), float(aoHeight));
    float2 fullSize = float2(u.params1.x, u.params1.y);
    float2 uv = (float2(float(gid.x), float(gid.y)) + 0.5) / aoSize;
    // M28: linear depth sampling removes the nearest-texel moire that the
    // fixed spiral left as horizontal bands on sand and other curved ground.
    constexpr sampler depthSampler(coord::normalized,
                                   filter::linear,
                                   address::clamp_to_edge);

    float centerDepth = depthTex.sample(depthSampler, uv).r;
    if (centerDepth >= 0.9999) {
        outTexture.write(float4(1.0), gid);
        return;
    }

    float3 viewPos = unprojectView(uv, centerDepth, u.invProjection);
    float2 fullTexel = 1.0 / fullSize;

    float depthRight = depthTex.sample(depthSampler, uv + float2(fullTexel.x, 0.0)).r;
    float depthUp = depthTex.sample(depthSampler, uv - float2(0.0, fullTexel.y)).r;
    float3 posRight = unprojectView(uv + float2(fullTexel.x, 0.0), depthRight, u.invProjection);
    float3 posUp = unprojectView(uv - float2(0.0, fullTexel.y), depthUp, u.invProjection);
    float3 normal = cross(posRight - viewPos, posUp - viewPos);
    float normalLength = length(normal);
    if (normalLength > 0.00001) {
        normal /= normalLength;
    } else {
        normal = float3(0.0, 0.0, 1.0);
    }

    float radius = max(u.params0.x, 0.01);
    float bias = max(u.params0.y, 0.0);
    float intensity = max(u.params0.z, 0.01);
    int sampleCount = clamp(int(u.params0.w), 1, 32);

    // M28: row-balanced rotation. Each row cycles through all eight angles
    // (3 and 8 are coprime), so the row average of the occlusion count is
    // constant and no horizontal bands form; the 5x5 blur smooths the rest.
    float noise = fract((float(gid.x) * 3.0 + float(gid.y) * 5.0) / 8.0);
    float noiseAngle = noise * 6.2831853;

    float3 upAxis = abs(normal.z) < 0.99 ? float3(0.0, 0.0, 1.0) : float3(1.0, 0.0, 0.0);
    float3 tangent = normalize(cross(upAxis, normal));
    float3 bitangent = cross(normal, tangent);

    float occlusion = 0.0;
    for (int i = 0; i < sampleCount; ++i) {
        float fi = (float(i) + 0.5) / float(sampleCount);
        float angle = float(i) * 2.39996323 + noiseAngle;
        float radial = sqrt(fi);
        float3 hemisphere = float3(cos(angle) * radial,
                                   sin(angle) * radial,
                                   sqrt(max(0.0, 1.0 - fi)));
        hemisphere *= mix(0.25, 1.0, fi);
        float3 tbn = float3(
            tangent.x * hemisphere.x + bitangent.x * hemisphere.y + normal.x * hemisphere.z,
            tangent.y * hemisphere.x + bitangent.y * hemisphere.y + normal.y * hemisphere.z,
            tangent.z * hemisphere.x + bitangent.z * hemisphere.y + normal.z * hemisphere.z
        );

        // M23 multi-scale: alternate a tight contact radius and the full radius.
        float sampleRadius = radius * (((i & 1) == 0) ? 0.45 : 1.0);
        float3 sampleView = viewPos + tbn * sampleRadius;
        float4 clip = u.projection * float4(sampleView, 1.0);
        if (clip.w <= 0.0001) {
            continue;
        }
        float2 sampleUV = float2(clip.x / clip.w * 0.5 + 0.5, 0.5 - clip.y / clip.w * 0.5);
        if (sampleUV.x < 0.0 || sampleUV.x > 1.0 || sampleUV.y < 0.0 || sampleUV.y > 1.0) {
            continue;
        }
        float sampleRaw = depthTex.sample(depthSampler, sampleUV).r;
        if (sampleRaw >= 0.9999) {
            continue;
        }
        float3 occluder = unprojectView(sampleUV, sampleRaw, u.invProjection);
        // M28: reject occluders that sit on the centre tangent plane. Without
        // this, flat sand, road and water self-occlude at grazing angles and
        // the rotated kernel leaves fixed horizontal bands on the ground.
        float planeDist = dot(occluder - viewPos, normal);
        // View space looks down -Z: a larger z is closer to the camera.
        float occluded = (planeDist >= bias && occluder.z >= sampleView.z + bias) ? 1.0 : 0.0;
        float range = smoothstep(0.0, 1.0, sampleRadius / max(abs(viewPos.z - occluder.z), 0.0001));
        occlusion += occluded * range;
    }

    float ao = saturate(1.0 - occlusion / float(sampleCount));
    ao = pow(ao, intensity);
    outTexture.write(float4(ao, ao, ao, 1.0), gid);
}

static float linearizeSceneDepth(float rawDepth, float nearZ, float farZ) {
    return (nearZ * farZ) / max(farZ - rawDepth * (farZ - nearZ), 1.0e-4);
}

// Depth-aware 3x3 bilateral blur at half resolution. Neighbours with a very
// different linear depth get little weight, so edges stay sharp while noise
// from the rotated hemisphere kernel is smoothed.
kernel void ssaoBlurKernel(texture2d<float, access::sample> aoTex [[texture(0)]],
                           texture2d<float, access::sample> depthTex [[texture(1)]],
                           texture2d<float, access::write> outTexture [[texture(2)]],
                           constant SSAOBlurUniforms &u [[buffer(0)]],
                           uint2 gid [[thread_position_in_grid]]) {
    uint aoWidth = uint(u.params0.x);
    uint aoHeight = uint(u.params0.y);
    if (gid.x >= aoWidth || gid.y >= aoHeight) {
        return;
    }

    float2 aoPixel = 1.0 / float2(float(aoWidth), float(aoHeight));
    float2 uv = (float2(float(gid.x), float(gid.y)) + 0.5) * aoPixel;
    constexpr sampler linearSampler(coord::normalized,
                                    filter::linear,
                                    address::clamp_to_edge);
    constexpr sampler depthSampler(coord::normalized,
                                   filter::nearest,
                                   address::clamp_to_edge);

    float centerLinear = linearizeSceneDepth(depthTex.sample(depthSampler, uv).r, u.params1.x, u.params1.y);
    float sigma = max(u.params1.z, 0.01);

    float sum = 0.0;
    float weightSum = 0.0;
    // M28: 5x5 bilateral blur smooths the fixed spiral pattern without
    // crossing depth edges.
    for (int dy = -2; dy <= 2; ++dy) {
        for (int dx = -2; dx <= 2; ++dx) {
            float2 neighborUV = uv + float2(float(dx), float(dy)) * aoPixel;
            float neighborLinear = linearizeSceneDepth(depthTex.sample(depthSampler, neighborUV).r, u.params1.x, u.params1.y);
            float spatial = 1.0 / (1.0 + float(dx * dx + dy * dy));
            float range = exp(-abs(neighborLinear - centerLinear) * sigma);
            float weight = spatial * range;
            sum += aoTex.sample(linearSampler, neighborUV).r * weight;
            weightSum += weight;
        }
    }

    float ao = saturate(sum / max(weightSum, 1.0e-5));
    outTexture.write(float4(ao, ao, ao, 1.0), gid);
}

// MARK: - Reflections (ray traced, screen-space, cubemap, denoise)

// Shared reflection surface setup. The wetness mask comes from the scene
// texture alpha. Normal comes from the depth reconstruction plus animated
// rain ripple slope. Only puddle and water pixels return valid = true.
static ReflectionSurface prepareReflectionSurface(float wetness,
                                                  float rawDepth,
                                                  float depthRight,
                                                  float depthUp,
                                                  float2 uv,
                                                  float2 uvRight,
                                                  float2 uvUp,
                                                  constant ReflectionUniforms &u) {
    ReflectionSurface s;
    s.valid = false;
    s.wetness = 0.0;
    s.origin = float3(0.0);
    s.normal = float3(0.0, 1.0, 0.0);
    s.viewDir = float3(0.0, 0.0, 1.0);
    s.reflectDir = float3(0.0, 1.0, 0.0);
    if (wetness <= 0.01 || rawDepth >= 0.9999) {
        return s;
    }

    float4 worldH = u.invViewProjection * float4(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, rawDepth, 1.0);
    float w = abs(worldH.w) > 1.0e-6 ? worldH.w : 1.0;
    float3 worldPos = worldH.xyz / w;

    float4 rightH = u.invViewProjection * float4(uvRight.x * 2.0 - 1.0, 1.0 - uvRight.y * 2.0, depthRight, 1.0);
    float4 upH = u.invViewProjection * float4(uvUp.x * 2.0 - 1.0, 1.0 - uvUp.y * 2.0, depthUp, 1.0);
    float wr = abs(rightH.w) > 1.0e-6 ? rightH.w : 1.0;
    float wu = abs(upH.w) > 1.0e-6 ? upH.w : 1.0;
    float3 posRight = rightH.xyz / wr;
    float3 posUp = upH.xyz / wu;

    float3 geometricNormal = cross(posRight - worldPos, posUp - worldPos);
    float3 N = safeNormalize(geometricNormal, float3(0.0, 1.0, 0.0));
    if (N.y < 0.0) {
        N = -N;
    }

    // Ocean water is further out and has stronger ripples than puddles.
    bool isOcean = worldPos.z < -551.0;
    float rippleStrength = isOcean ? 0.22 : 0.11;
    float2 ripple = rainRippleGradient(worldPos.xz * (isOcean ? 1.5 : 1.0), u.params1.x) * rippleStrength;
    N = safeNormalize(N + float3(ripple.x, 0.0, ripple.y), float3(0.0, 1.0, 0.0));

    float3 V = safeNormalize(u.cameraPosition.xyz - worldPos, float3(0.0, 0.0, 1.0));
    float3 R = reflect(-V, N);
    if (R.y < 0.03) {
        R.y = 0.03;
    }
    R = safeNormalize(R, float3(0.0, 1.0, 0.0));

    float bias = max(u.params1.w, 0.005);
    s.origin = worldPos + N * bias;
    s.normal = N;
    s.viewDir = V;
    s.reflectDir = R;
    s.wetness = saturate(wetness);
    s.valid = true;
    return s;
}

static ReflectionSurface sampleReflectionSurface(texture2d<float, access::sample> sceneTex,
                                                 texture2d<float, access::sample> depthTex,
                                                 texture2d<float, access::sample> maskTex,
                                                 constant ReflectionUniforms &u,
                                                 uint2 gid,
                                                 uint width,
                                                 uint height) {
    float2 fullSize = float2(max(u.params0.x, 1.0), max(u.params0.y, 1.0));
    float2 uv = (float2(float(gid.x), float(gid.y)) + 0.5) / float2(float(max(width, 1u)), float(max(height, 1u)));
    constexpr sampler nearestSampler(coord::normalized, filter::nearest, address::clamp_to_edge);
    float wet = sceneTex.sample(nearestSampler, uv).a;
    float rawDepth = depthTex.sample(nearestSampler, uv).r;
    float2 texel = 1.0 / fullSize;
    float2 uvRight = min(max(uv + float2(texel.x, 0.0), float2(0.0)), float2(1.0));
    float2 uvUp = min(max(uv + float2(0.0, -texel.y), float2(0.0)), float2(1.0));
    float dRight = depthTex.sample(nearestSampler, uvRight).r;
    float dUp = depthTex.sample(nearestSampler, uvUp).r;

    // M19: trace only masked high-value pixels. Wet road and ocean use their
    // wetness; car clearcoat, glass and key storefronts keep at least 0.65.
    uint maskBits = uint(saturate(maskTex.sample(nearestSampler, uv).r) * 255.0 + 0.5);
    float maskWet = 0.0;
    if ((maskBits & 3u) != 0u) {
        maskWet = max(maskWet, wet);
    }
    if ((maskBits & 28u) != 0u) {
        maskWet = max(maskWet, max(wet, 0.65));
    }
    return prepareReflectionSurface(maskWet, rawDepth, dRight, dUp, uv, uvRight, uvUp, u);
}

// M19 cheap environment for ray misses and the Low cubemap fallback: sky
// gradient, sun glow and three neon city lobes. Much cheaper than the full
// sky model, so masked rays and the Low fallback stay light.
static float3 evaluateReflectionEnvironment(float3 dir, constant FrameUniforms &frame) {
    float3 d = safeNormalize(dir, float3(0.0, 1.0, 0.0));
    float up = saturate(d.y * 0.5 + 0.5);
    float3 color = mix(frame.skyHorizonColor.rgb, frame.skyMiddleColor.rgb, smoothstep(0.0, 0.35, up));
    color = mix(color, frame.skyZenithColor.rgb, smoothstep(0.35, 1.0, up));
    float night = saturate(frame.cycleParams.x);
    float sun = pow(saturate(dot(d, normalize(frame.sunDirection.xyz))), 24.0);
    color += frame.sunLowColor.rgb * sun * 0.35 * (1.0 - night * 0.6);
    float lobeA = pow(saturate(dot(d, normalize(float3(0.30, 0.18, -0.93)))), 6.0);
    float lobeB = pow(saturate(dot(d, normalize(float3(-0.75, 0.25, -0.60)))), 8.0);
    float lobeC = pow(saturate(dot(d, normalize(float3(0.75, 0.30, -0.55)))), 8.0);
    float glow = 0.35 + 0.65 * night;
    color += float3(1.00, 0.45, 0.14) * lobeA * 0.9 * glow;
    color += float3(1.00, 0.18, 0.50) * lobeB * 0.8 * glow;
    color += float3(0.10, 0.85, 0.95) * lobeC * 0.75 * glow;
    return max(color, float3(0.0));
}

// 1. Hardware ray-traced reflections (A17 Pro / Metal 3). M19 traces only
// masked high-value pixels at quarter resolution, one ray per masked pixel,
// and uses the cheap environment on a miss. Atomic counters record rays,
// masked pixels and threads for the frame log.
kernel void reflectionRTKernel(texture2d<float, access::sample> sceneTex [[texture(0)]],
                               texture2d<float, access::sample> depthTex [[texture(1)]],
                               texture2d<float, access::write> outTex [[texture(2)]],
                               texture2d<float, access::sample> maskTex [[texture(3)]],
                               constant ReflectionUniforms &u [[buffer(0)]],
                               primitive_acceleration_structure accel [[buffer(1)]],
                               device const MeshVertex *vertices [[buffer(2)]],
                               device const uint *indices [[buffer(3)]],
                               constant FrameUniforms &frame [[buffer(4)]],
                               device atomic_uint *counters [[buffer(5)]],
                               texturecube<float, access::sample> m23Environment [[texture(4)]],
                               constant M23Uniforms &m23 [[buffer(6)]],
                               uint2 gid [[thread_position_in_grid]]) {
    uint width = outTex.get_width();
    uint height = outTex.get_height();
    if (gid.x >= width || gid.y >= height) {
        return;
    }
    atomic_fetch_add_explicit(&counters[2], 1u, memory_order_relaxed);
    ReflectionSurface s = sampleReflectionSurface(sceneTex, depthTex, maskTex, u, gid, width, height);
    if (!s.valid) {
        outTex.write(float4(0.0), gid);
        return;
    }
    atomic_fetch_add_explicit(&counters[1], 1u, memory_order_relaxed);

    ray r;
    r.origin = s.origin;
    r.direction = s.reflectDir;
    r.min_distance = 0.02;
    r.max_distance = max(u.params1.z, 1.0);

    // M19: one ray per masked pixel.
    atomic_fetch_add_explicit(&counters[0], 1u, memory_order_relaxed);
    intersector<triangle_data> isect;
    intersection_result<triangle_data> hit = isect.intersect(r, accel);

    float3 color;
    if (hit.type == intersection_type::triangle) {
        float2 bary = hit.triangle_barycentric_coord;
        uint baseIndex = hit.primitive_id * 3u;
        uint i0 = indices[baseIndex];
        uint i1 = indices[baseIndex + 1u];
        uint i2 = indices[baseIndex + 2u];
        MeshVertex v0 = vertices[i0];
        MeshVertex v1 = vertices[i1];
        MeshVertex v2 = vertices[i2];
        float w0 = 1.0 - bary.x - bary.y;
        float3 n = safeNormalize(v0.normal * w0 + v1.normal * bary.x + v2.normal * bary.y, float3(0.0, 1.0, 0.0));
        float3 baseColor = v0.color * w0 + v1.color * bary.x + v2.color * bary.y;
        float4 params = v0.params * w0 + v1.params * bary.x + v2.params * bary.y;
        float metallic = saturate(params.x);
        float roughness = clamp(params.y, 0.04, 1.0);
        float emissive = (params.w > 8.5 && params.w < 9.5) ? 0.0 : max(params.z, 0.0);

        float3 keyDir = normalize(frame.keyLightDirection.xyz);
        float NdotL = saturate(dot(n, keyDir));
        float hemi = n.y * 0.5 + 0.5;
        float3 ambient = mix(frame.groundAmbient.rgb, frame.skyAmbient.rgb, hemi);
        float3 diffuse = baseColor * (1.0 - metallic);
        float emissiveGate = (params.w > 2.5 && params.w < 3.5) ? 1.0 : smoothstep(0.12, 0.55, frame.cycleParams.x);
        color = diffuse * (ambient + frame.keyLightColor.rgb * NdotL * 0.55) + baseColor * emissive * emissiveGate;

        float3 toEye = -r.direction;
        float3 H = safeNormalize(toEye + keyDir, n);
        float specPower = mix(180.0, 8.0, roughness);
        color += frame.keyLightColor.rgb * pow(saturate(dot(n, H)), specPower) * (1.0 - roughness) * NdotL * 0.6;

        float fogFactor = saturate(1.0 - exp(-hit.distance * frame.fogColor.a));
        color = mix(color, frame.fogColor.rgb, fogFactor * 0.5);
    } else {
        constexpr sampler m23EnvSampler(coord::normalized, filter::linear, mip_filter::linear, address::clamp_to_edge);
        float envMip = max(m23.envParams.y - 1.0, 0.0);
        color = m23Environment.sample(m23EnvSampler, s.reflectDir, level(saturate(1.0 - s.wetness) * envMip)).rgb;
    }

    // Damp asphalt roughs the mirror; puddles stay sharp.
    float luminance = dot(color, float3(0.2126, 0.7152, 0.0722));
    float roughAtten = mix(0.55, 1.0, s.wetness);
    color = mix(float3(luminance) * 0.75, color, roughAtten);

    outTex.write(float4(max(color, float3(0.0)), s.wetness), gid);
}

// 2. Screen-space reflection fallback: marches the reflection ray through
// the scene depth buffer and samples scene colour on a hit. Uses the sky on a
// miss, so devices without ray tracing still get full-scene fallback colour.
kernel void reflectionSSRKernel(texture2d<float, access::sample> sceneTex [[texture(0)]],
                                texture2d<float, access::sample> depthTex [[texture(1)]],
                                texture2d<float, access::write> outTex [[texture(2)]],
                                texture2d<float, access::sample> maskTex [[texture(3)]],
                                constant ReflectionUniforms &u [[buffer(0)]],
                                constant FrameUniforms &frame [[buffer(1)]],
                                texturecube<float, access::sample> m23Environment [[texture(4)]],
                                constant M23Uniforms &m23 [[buffer(2)]],
                                uint2 gid [[thread_position_in_grid]]) {
    uint width = outTex.get_width();
    uint height = outTex.get_height();
    if (gid.x >= width || gid.y >= height) {
        return;
    }
    ReflectionSurface s = sampleReflectionSurface(sceneTex, depthTex, maskTex, u, gid, width, height);
    if (!s.valid) {
        outTex.write(float4(0.0), gid);
        return;
    }

    constexpr sampler depthSampler(coord::normalized, filter::nearest, address::clamp_to_edge);
    constexpr sampler colorSampler(coord::normalized, filter::linear, address::clamp_to_edge);
    constexpr sampler m23EnvSampler(coord::normalized, filter::linear, mip_filter::linear, address::clamp_to_edge);
    float envMip = max(m23.envParams.y - 1.0, 0.0);
    float3 skyColor = m23Environment.sample(m23EnvSampler, s.reflectDir, level(saturate(1.0 - s.wetness) * envMip)).rgb;
    float3 color = skyColor;
    float maxDistance = max(u.params1.z, 1.0);
    float t = 0.25;
    float3 pos = s.origin;
    for (int i = 0; i < 40; ++i) {
        pos += s.reflectDir * t;
        if (pos.y > 30.0 || pos.y < -0.2) {
            break;
        }
        float4 clip = u.viewProjection * float4(pos, 1.0);
        if (clip.w <= 0.0001) {
            break;
        }
        float2 suv = float2(clip.x / clip.w * 0.5 + 0.5, 0.5 - clip.y / clip.w * 0.5);
        if (suv.x < 0.0 || suv.x > 1.0 || suv.y < 0.0 || suv.y > 1.0) {
            break;
        }
        float sceneRaw = depthTex.sample(depthSampler, suv).r;
        if (sceneRaw >= 0.9999) {
            t *= 1.14;
            if (t > maxDistance) {
                break;
            }
            continue;
        }
        float4 sw = u.invViewProjection * float4(suv.x * 2.0 - 1.0, 1.0 - suv.y * 2.0, sceneRaw, 1.0);
        float swW = abs(sw.w) > 1.0e-6 ? sw.w : 1.0;
        float3 scenePos = sw.xyz / swW;
        float rayDist = length(pos - s.origin);
        float sceneDist = length(scenePos - s.origin);
        if (sceneDist <= rayDist + 0.12 && sceneDist >= rayDist - 1.2) {
            float3 hitColor = sceneTex.sample(colorSampler, suv).rgb;
            float fade = saturate(1.0 - rayDist / maxDistance);
            color = mix(skyColor, hitColor, fade);
            break;
        }
        t *= 1.14;
        if (t > maxDistance) {
            break;
        }
    }

    outTex.write(float4(max(color, float3(0.0)), s.wetness), gid);
}

// 3. Cubemap-style environment fallback for Low quality: cheap sky gradient,
// sun glow and three neon city-glow lobes at quarter resolution. Always
// available, so Low gets real reflections without ray tracing.
kernel void reflectionCubemapKernel(texture2d<float, access::sample> sceneTex [[texture(0)]],
                                    texture2d<float, access::sample> depthTex [[texture(1)]],
                                    texture2d<float, access::write> outTex [[texture(2)]],
                                    texture2d<float, access::sample> maskTex [[texture(3)]],
                                    constant ReflectionUniforms &u [[buffer(0)]],
                                    constant FrameUniforms &frame [[buffer(1)]],
                                    texturecube<float, access::sample> m23Environment [[texture(4)]],
                                    constant M23Uniforms &m23 [[buffer(2)]],
                                    uint2 gid [[thread_position_in_grid]]) {
    uint width = outTex.get_width();
    uint height = outTex.get_height();
    if (gid.x >= width || gid.y >= height) {
        return;
    }
    ReflectionSurface s = sampleReflectionSurface(sceneTex, depthTex, maskTex, u, gid, width, height);
    if (!s.valid) {
        outTex.write(float4(0.0), gid);
        return;
    }

    constexpr sampler m23EnvSampler(coord::normalized, filter::linear, mip_filter::linear, address::clamp_to_edge);
    float envMip = max(m23.envParams.y - 1.0, 0.0);
    float3 d = safeNormalize(s.reflectDir, float3(0.0, 1.0, 0.0));
    float3 color = m23Environment.sample(m23EnvSampler, d, level(saturate(1.0 - s.wetness) * envMip)).rgb;
    outTex.write(float4(max(color, float3(0.0)), s.wetness), gid);
}

// 4. Depth-aware 3x3 bilateral denoise at half resolution. Neighbour colours
// with a very different linear depth get little weight, so the reflection
// keeps sharp puddle edges while the ray noise is smoothed.
kernel void reflectionDenoiseKernel(texture2d<float, access::sample> reflTex [[texture(0)]],
                                    texture2d<float, access::sample> depthTex [[texture(1)]],
                                    texture2d<float, access::write> outTex [[texture(2)]],
                                    constant ReflectionUniforms &u [[buffer(0)]],
                                    uint2 gid [[thread_position_in_grid]]) {
    uint width = outTex.get_width();
    uint height = outTex.get_height();
    if (gid.x >= width || gid.y >= height) {
        return;
    }
    float2 size = float2(float(max(width, 1u)), float(max(height, 1u)));
    float2 uv = (float2(float(gid.x), float(gid.y)) + 0.5) / size;
    float2 texel = 1.0 / size;
    constexpr sampler reflSampler(coord::normalized, filter::linear, address::clamp_to_edge);
    constexpr sampler depthSampler(coord::normalized, filter::nearest, address::clamp_to_edge);

    // M19 Low fallback: cheap 2x2 box denoise at quarter resolution.
    if (u.params2.w > 0.5) {
        float3 boxColor = float3(0.0);
        float boxMask = 0.0;
        for (int dy = 0; dy < 2; ++dy) {
            for (int dx = 0; dx < 2; ++dx) {
                float2 nuv = uv + (float2(float(dx), float(dy)) - 0.5) * texel;
                float2 cuv = min(max(nuv, float2(0.0)), float2(1.0));
                float4 tap = reflTex.sample(reflSampler, cuv);
                boxColor += tap.rgb;
                boxMask += tap.a;
            }
        }
        outTex.write(float4(max(boxColor * 0.25, float3(0.0)), saturate(boxMask * 0.25)), gid);
        return;
    }

    float centerLinear = linearizeSceneDepth(depthTex.sample(depthSampler, uv).r, 0.1, 450.0);
    float sigma = max(u.params2.x, 0.01);

    float3 sumColor = float3(0.0);
    float sumMask = 0.0;
    float weightSum = 0.0;
    for (int dy = -1; dy <= 1; ++dy) {
        for (int dx = -1; dx <= 1; ++dx) {
            float2 nuv = uv + float2(float(dx), float(dy)) * texel;
            float2 cuv = min(max(nuv, float2(0.0)), float2(1.0));
            float neighborLinear = linearizeSceneDepth(depthTex.sample(depthSampler, cuv).r, 0.1, 450.0);
            float spatial = (dx == 0 && dy == 0) ? 1.0 : ((dx == 0 || dy == 0) ? 0.5 : 0.25);
            float range = exp(-abs(neighborLinear - centerLinear) * sigma);
            float4 tap = reflTex.sample(reflSampler, cuv);
            float maskWeight = tap.a > 0.001 ? 1.0 : 0.25;
            float wgt = spatial * range * maskWeight;
            sumColor += tap.rgb * wgt;
            sumMask += tap.a * wgt;
            weightSum += wgt;
        }
    }
    float inv = 1.0 / max(weightSum, 1.0e-5);
    float3 result = sumColor * inv;
    float mask = saturate(sumMask * inv);
    outTex.write(float4(max(result, float3(0.0)), mask), gid);
}

// MARK: - Bloom

// 13-tap HDR downsample (Jimenez / Call of Duty style). The first level applies
// the soft threshold and a Karis weight per tap to suppress fireflies.
static float3 downsample13(texture2d<float, access::sample> src,
                           float2 uv,
                           float2 texel,
                           float threshold,
                           float applyThreshold) {
    constexpr sampler linearSampler(coord::normalized,
                                    filter::linear,
                                    address::clamp_to_edge);
    float3 taps[13] = {
        src.sample(linearSampler, uv + texel * float2(-2.0, -2.0)).rgb,
        src.sample(linearSampler, uv + texel * float2( 0.0, -2.0)).rgb,
        src.sample(linearSampler, uv + texel * float2( 2.0, -2.0)).rgb,
        src.sample(linearSampler, uv + texel * float2(-2.0,  0.0)).rgb,
        src.sample(linearSampler, uv + texel * float2( 0.0,  0.0)).rgb,
        src.sample(linearSampler, uv + texel * float2( 2.0,  0.0)).rgb,
        src.sample(linearSampler, uv + texel * float2(-2.0,  2.0)).rgb,
        src.sample(linearSampler, uv + texel * float2( 0.0,  2.0)).rgb,
        src.sample(linearSampler, uv + texel * float2( 2.0,  2.0)).rgb,
        src.sample(linearSampler, uv + texel * float2(-1.0, -1.0)).rgb,
        src.sample(linearSampler, uv + texel * float2( 1.0, -1.0)).rgb,
        src.sample(linearSampler, uv + texel * float2(-1.0,  1.0)).rgb,
        src.sample(linearSampler, uv + texel * float2( 1.0,  1.0)).rgb
    };
    float weights[13] = {
        0.03125, 0.0625, 0.03125,
        0.0625, 0.125, 0.0625,
        0.03125, 0.0625, 0.03125,
        0.125, 0.125, 0.125, 0.125
    };

    float3 sum = float3(0.0);
    float weightSum = 0.0;
    for (int i = 0; i < 13; ++i) {
        float3 c = taps[i];
        float w = weights[i];
        if (applyThreshold > 0.5) {
            float brightness = max(c.r, max(c.g, c.b));
            float contribution = max(brightness - threshold, 0.0) / max(brightness, 1.0e-4);
            c *= contribution;
            w /= (1.0 + max(c.r, max(c.g, c.b)));
        }
        sum += c * w;
        weightSum += w;
    }
    return sum / max(weightSum, 1.0e-5);
}

kernel void bloomDownsample(texture2d<float, access::sample> src [[texture(0)]],
                            texture2d<float, access::write> dst [[texture(1)]],
                            constant BloomUniforms &u [[buffer(0)]],
                            uint2 gid [[thread_position_in_grid]]) {
    uint width = dst.get_width();
    uint height = dst.get_height();
    if (gid.x >= width || gid.y >= height) {
        return;
    }
    float2 dstSize = float2(float(width), float(height));
    float2 uv = (float2(float(gid.x), float(gid.y)) + 0.5) / dstSize;
    float2 texel = float2(u.params0.x, u.params0.y);
    float3 color = downsample13(src, uv, texel, u.params0.z, u.params0.w);
    dst.write(float4(max(color, float3(0.0)), 1.0), gid);
}

kernel void bloomUpsample(texture2d<float, access::sample> src [[texture(0)]],
                          texture2d<float, access::sample> base [[texture(1)]],
                          texture2d<float, access::write> dst [[texture(2)]],
                          constant BloomUniforms &u [[buffer(0)]],
                          uint2 gid [[thread_position_in_grid]]) {
    uint width = dst.get_width();
    uint height = dst.get_height();
    if (gid.x >= width || gid.y >= height) {
        return;
    }
    float2 dstSize = float2(float(width), float(height));
    float2 uv = (float2(float(gid.x), float(gid.y)) + 0.5) / dstSize;
    constexpr sampler s(coord::normalized, filter::linear, address::clamp_to_edge);
    float2 t = float2(u.params0.x, u.params0.y);

    // 9-tap tent filter.
    float3 tent = src.sample(s, uv).rgb * 4.0;
    tent += src.sample(s, uv + t * float2(-1.0, 0.0)).rgb * 2.0;
    tent += src.sample(s, uv + t * float2( 1.0, 0.0)).rgb * 2.0;
    tent += src.sample(s, uv + t * float2(0.0, -1.0)).rgb * 2.0;
    tent += src.sample(s, uv + t * float2(0.0,  1.0)).rgb * 2.0;
    tent += src.sample(s, uv + t * float2(-1.0, -1.0)).rgb;
    tent += src.sample(s, uv + t * float2( 1.0, -1.0)).rgb;
    tent += src.sample(s, uv + t * float2(-1.0,  1.0)).rgb;
    tent += src.sample(s, uv + t * float2( 1.0,  1.0)).rgb;
    tent /= 16.0;

    float3 result = base.sample(s, uv).rgb * u.params1.x + tent * u.params1.y;
    dst.write(float4(max(result, float3(0.0)), 1.0), gid);
}

// MARK: - Auto exposure

// One threadgroup of 256 threads samples a 64x64 grid (4096 samples) of the
// HDR scene, reduces average log2 luminance, and adapts the exposure with an
// eye-adaptation curve. The previous exposure is read from a 1x1 texture and
// the new value is written to a second 1x1 texture (ping-pong, no CPU stall).
kernel void autoExposureKernel(texture2d<float, access::sample> hdrTex [[texture(0)]],
                               texture2d<float, access::sample> exposureRead [[texture(1)]],
                               texture2d<float, access::write> exposureWrite [[texture(2)]],
                               constant ExposureUniforms &u [[buffer(0)]],
                               device float4 *telemetry [[buffer(1)]],
                               uint tid [[thread_index_in_threadgroup]]) {
    threadgroup float sharedSum[256];
    constexpr sampler hdrSampler(coord::normalized, filter::linear, address::clamp_to_edge);
    constexpr sampler exposureSampler(coord::normalized, filter::nearest, address::clamp_to_edge);

    float sumLog = 0.0;
    for (uint k = 0u; k < 16u; ++k) {
        uint index = min(tid, 255u) + k * 256u;
        uint gx = index & 63u;
        uint gy = index >> 6u;
        float2 uv = float2((float(gx) + 0.5) / 64.0, (float(gy) + 0.5) / 64.0);
        float3 c = hdrTex.sample(hdrSampler, uv).rgb;
        float lum = dot(c, float3(0.2126, 0.7152, 0.0722));
        if (!(lum > 0.0)) {
            lum = 0.0001;
        }
        sumLog += log2(max(lum, 0.0001));
    }

    uint clampedTid = min(tid, 255u);
    sharedSum[clampedTid] = sumLog;
    threadgroup_barrier(mem_flags::mem_threadgroup);
    for (uint stride = 128u; stride > 0u; stride >>= 1u) {
        if (clampedTid < stride) {
            sharedSum[clampedTid] += sharedSum[clampedTid + stride];
        }
        threadgroup_barrier(mem_flags::mem_threadgroup);
    }

    if (clampedTid == 0u) {
        float averageLog = sharedSum[0] / 4096.0;
        float averageLuminance = exp2(averageLog);
        float previous = exposureRead.sample(exposureSampler, float2(0.5, 0.5)).r;
        if (!(previous > 0.0) || !(previous < 64.0)) {
            previous = 1.0;
        }
        float key = max(u.params0.y, 0.001);
        float minExposure = max(u.params0.z, 0.01);
        float maxExposure = max(u.params0.w, minExposure);
        float target = clamp(key / max(averageLuminance, 0.00001), minExposure, maxExposure);
        float dt = clamp(u.params0.x, 0.0, 0.1);
        float speed = target > previous ? u.params1.x : u.params1.y;
        float alpha = 1.0 - exp(-dt * max(speed, 0.01));
        float next = clamp(previous + (target - previous) * alpha, minExposure, maxExposure);
        if (u.params1.z < 0.5) {
            next = 1.0;
        }
        exposureWrite.write(float4(next, 0.0, 0.0, 0.0), uint2(0u, 0u));
        telemetry[0] = float4(next, averageLuminance, target, 0.0);
    }
}

// MARK: - Tone mapping and final composite

vertex FullScreenOut toneMapVertex(uint vertexID [[vertex_id]]) {
    FullScreenOut out;
    out.ndc = fullScreenNDC(vertexID);
    out.position = float4(out.ndc, 0.0, 1.0);
    return out;
}

static float3 acesToneMap(float3 x) {
    float3 numerator = x * (float3(2.51) * x + float3(0.03));
    float3 denominator = x * (float3(2.43) * x + float3(0.59)) + float3(0.14);
    return saturate(numerator / denominator);
}

// M21 filmic tone map. Keeps deep blacks, adds midtone contrast, protects
// saturation and rolls highlights off smoothly. Mirrors M21LightingRules.toneMap.
static float3 m21ToneMap(float3 x) {
    x = max(x, float3(0.0));
    float3 base = (x * (float3(2.51) * x + float3(0.03))) / (x * (float3(2.43) * x + float3(0.59)) + float3(0.14));
    float bp = 0.012;
    float3 lifted = max(base - float3(bp), float3(0.0)) / (1.0 - bp);
    float3 contrasted = pow(min(lifted, float3(1.0)), float3(1.08));
    float luma = dot(contrasted, float3(0.2126, 0.7152, 0.0722));
    float3 saturated = max(float3(luma) + (contrasted - float3(luma)) * 1.10, float3(0.0));
    float3 over = max(saturated - float3(0.75), float3(0.0));
    return min(saturated / (1.0 + 0.92 * over), float3(1.0));
}

// M23 ACES Filmic tone map with a controlled grade. Mirrors
// M23LightingRules.toneMap in M23Core.swift.
static float3 m23ToneMap(float3 x) {
    x = max(x, float3(0.0));
    float3 base = acesToneMap(x);
    float bp = 0.004;
    float3 lifted = max(base - float3(bp), float3(0.0)) / (1.0 - bp);
    float3 contrasted = pow(min(lifted, float3(1.0)), float3(1.06));
    float luma = dot(contrasted, float3(0.2126, 0.7152, 0.0722));
    float3 saturated = max(float3(luma) + (contrasted - float3(luma)) * 1.08, float3(0.0));
    float3 over = max(saturated - float3(0.85), float3(0.0));
    return min(saturated / (1.0 + 0.90 * over), float3(1.0));
}

// M34 AgX-inspired filmic tone map (medium/high tiers). Mirrors
// M34EngineMath.agxToneMap: inset matrix, sigmoid curve with contrast, gentle
// desaturation of extreme highlights so neon and lamps roll off cleanly.
static float3 m34AgxToneMap(float3 x) {
    x = max(x, float3(0.0));
    const float3x3 inset = float3x3(
        float3(0.842, 0.078, 0.079),
        float3(0.079, 0.820, 0.101),
        float3(0.079, 0.079, 0.842));
    float3 v = inset * x;
    float a = 2.10;
    float b = 0.04;
    float c = 1.95;
    float d = 0.60;
    float e = 0.14;
    v = (v * (a * v + b)) / (v * (c * v + d) + e);
    float3 curve = pow(clamp(v, 0.0, 1.0), float3(0.92));
    float luma = dot(curve, float3(0.2126, 0.7152, 0.0722));
    float3 outCol = mix(curve, float3(luma), 0.12);
    // Gentle highlight rolloff keeps night lamps and neon below white clip.
    float peak = max(outCol.r, max(outCol.g, outCol.b));
    float roll = 1.0 - 0.10 * smoothstep(0.72, 1.0, peak);
    return clamp(outCol * roll, 0.0, 1.0);
}

static float readExposure(constant FrameUniforms &frame,
                          texture2d<float, access::sample> exposureTexture) {
    constexpr sampler exposureSampler(coord::normalized,
                                      filter::nearest,
                                      address::clamp_to_edge);
    float autoExposure = exposureTexture.sample(exposureSampler, float2(0.5, 0.5)).r;
    if (!(autoExposure > 0.0) || !(autoExposure < 64.0)) {
        autoExposure = 1.0;
    }
    float bias = max(frame.exposureParams.x, 0.01);
    return clamp(autoExposure * bias, 0.02, 16.0);
}

fragment float4 toneMapFragment(FullScreenOut in [[stage_in]],
                                constant FrameUniforms &frame [[buffer(0)]],
                                texture2d<float, access::sample> sceneTexture [[texture(0)]],
                                texture2d<float, access::sample> aoTexture [[texture(1)]],
                                texture2d<float, access::sample> bloomTexture [[texture(2)]],
                                texture2d<float, access::sample> exposureTexture [[texture(3)]],
                                texture2d<float, access::sample> reflectionTexture [[texture(4)]],
                                texture2d<float, access::sample> depthTexture [[texture(5)]],
                                texture2d<float, access::sample> maskTexture [[texture(6)]],
                                texture2d<float, access::sample> indirectTexture [[texture(7)]],
                                texture2d<float, access::sample> giTexture [[texture(8)]],
                                constant M35PostUniforms &m35Post [[buffer(1)]],
                                constant M35ProbeTable &m35Probes [[buffer(2)]]) {
    constexpr sampler linearSampler(coord::normalized, filter::linear, address::clamp_to_edge);
    constexpr sampler nearestSampler(coord::normalized, filter::nearest, address::clamp_to_edge);

    // NDC y is up, while Metal texture v is down. Flip v to read the scene
    // texture upright.
    float2 uv = float2(in.ndc.x * 0.5 + 0.5, 0.5 - in.ndc.y * 0.5);
    float3 direct = sceneTexture.sample(linearSampler, uv).rgb;
    float3 indirect = indirectTexture.sample(linearSampler, uv).rgb;
    float wetMask = sceneTexture.sample(linearSampler, uv).a;
    // M19: weight reflections only on masked high-value surfaces. Wet road
    // and ocean use their wetness; car clearcoat, glass and key storefronts
    // keep at least 0.65; unmasked surfaces get no reflection.
    uint maskBits = uint(saturate(maskTexture.sample(nearestSampler, uv).r) * 255.0 + 0.5);
    float reflectMask = 0.0;
    if ((maskBits & 3u) != 0u) {
        reflectMask = max(reflectMask, wetMask);
    }
    // M25: reflections stay on wet streets, ocean and storefront glass so dry
    // paint, chrome and upper windows do not speckle.
    if ((maskBits & 16u) != 0u) {
        reflectMask = max(reflectMask, max(wetMask, 0.55));
    }
    // M34: medium/high also composite SSR/probe reflections on clearcoat car
    // paint and glass (bits 4 and 8); Low keeps the legacy mask set.
    if (frame.shadowParams.w > 0.5 && (maskBits & 12u) != 0u) {
        // M35: paint reflections stay restrained at night so thin body edges
        // do not mirror bright neon into long streaks.
        float carNight = saturate(frame.cycleParams.x);
        // M37: restore crisp night clearcoat reflections at a safe weight.
        float carWeight = ((maskBits & 4u) != 0u) ? mix(0.78, 0.30, carNight) : mix(0.85, 0.55, carNight);
        reflectMask = max(reflectMask, clamp(wetMask * carWeight, 0.0, 0.85));
    }
    float ao = aoTexture.sample(linearSampler, uv).r;
    // M33 pass 7: soft smoke bypasses SSAO so the rotated kernel leaves no
    // diagonal ripples on the bright puffs.
    if ((maskBits & 32u) != 0u) {
        ao = 1.0;
    }
    // M36: car glass stays clean and never picks up AO speckle.
    if ((maskBits & 64u) != 0u) {
        ao = 1.0;
    }
    float aoStrength = saturate(frame.fogParams.w);
    // M24: SSAO darkens indirect light fully and direct light softly so
    // contact creases read clearly without crushing sunlit faces.
    float aoMix = mix(1.0, saturate(ao), aoStrength);
    float aoDirect = mix(1.0, saturate(ao), aoStrength * 0.55);
    float3 hdr = direct * aoDirect + indirect * aoMix;
    // M35 Phase 2: probe-weighted SSGI from the denoised half-res buffer.
    if (m35Post.params0.y > 0.5 && m35Post.params0.x > 0.001 && (maskBits & 64u) == 0u) {
        float3 gi = giTexture.sample(linearSampler, uv).rgb;
        float probeW = 0.65;
        if (m35Probes.params.w > 0.5 && m35Probes.params.x > 0.5) {
            probeW = 0.45;
        }
        hdr += gi * m35Post.params0.x * probeW;
        hdr *= 1.0 + 0.15 * m35Post.params1.y;
    }
    float3 bloom = bloomTexture.sample(linearSampler, uv).rgb;
    float3 reflection = reflectionTexture.sample(linearSampler, uv).rgb;
    float debugView = frame.fogParams.z;
    float exposure = readExposure(frame, exposureTexture);
    float postGrain = saturate(frame.postParams.x);
    float postBlur = saturate(frame.postParams.y);
    float postVignette = saturate(frame.postParams.z);
    float postReflection = saturate(frame.postParams.w);

    // M9 speed motion blur: a few radial taps on the scene when the camera
    // or car is moving fast. Zero at rest, capped at a light smear.
    if (postBlur > 0.002) {
        float2 radial = (float2(0.5) - uv) * 0.040 * postBlur;
        float3 acc = hdr * 1.20;
        acc += sceneTexture.sample(linearSampler, clamp(uv + radial * 0.5, float2(0.001), float2(0.999))).rgb * 0.55;
        acc += sceneTexture.sample(linearSampler, clamp(uv + radial, float2(0.001), float2(0.999))).rgb * 0.40;
        acc += sceneTexture.sample(linearSampler, clamp(uv - radial * 0.45, float2(0.001), float2(0.999))).rgb * 0.45;
        hdr = acc / 2.60;
    }

    // Shadow debug view: the scene pass already wrote the cascade tint. Only
    // tone map it, with no AO, bloom, or exposure adaptation.
    if (debugView > 0.5 && debugView < 1.5) {
        return float4(acesToneMap(direct * 1.2), 1.0);
    }

    // SSAO debug view: show the blurred ambient occlusion texture as greyscale.
    if (debugView > 1.5 && debugView < 2.5) {
        float value = saturate(ao);
        return float4(value, value, value, 1.0);
    }

    // Bloom debug view: tone-mapped bloom only.
    if (debugView > 2.5 && debugView < 3.5) {
        float3 exposedBloom = bloom * max(frame.bloomParams.x, 0.0) * exposure;
        return float4(acesToneMap(exposedBloom), 1.0);
    }

    // Reflection debug view: denoised reflection buffer only.
    if (debugView > 3.5 && debugView < 4.5) {
        float3 exposedReflection = reflection * exposure;
        return float4(acesToneMap(exposedReflection), 1.0);
    }

    // M24 debug views 5-7: environment reflections, fog and raw ACES.
    if (debugView > 4.5 && debugView < 5.5) {
        return float4(acesToneMap(hdr * 1.2), 1.0);
    }
    if (debugView > 5.5 && debugView < 6.5) {
        return float4(acesToneMap(hdr * 1.2), 1.0);
    }
    if (debugView > 6.5 && debugView < 7.5) {
        float3 exposed = (direct * aoDirect + indirect * aoMix) * exposure;
        return float4(acesToneMap(exposed), 1.0);
    }

    // Reconstruct world position and normal from depth for the reflection
    // composite. Derivatives are taken before any non-uniform branch.
    float sceneRawDepth = depthTexture.sample(nearestSampler, uv).r;
    float4 worldH = frame.invViewProjection * float4(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, sceneRawDepth, 1.0);
    float worldW = abs(worldH.w) > 1.0e-6 ? worldH.w : 1.0;
    float3 worldPos = worldH.xyz / worldW;
    float3 ddxPos = dfdx(worldPos);
    float3 ddyPos = dfdy(worldPos);
    float3 geometricN = cross(ddxPos, ddyPos);
    float3 normalW = safeNormalize(geometricN, float3(0.0, 1.0, 0.0));
    if (normalW.y < 0.0) {
        normalW = -normalW;
    }
    float3 viewW = safeNormalize(frame.cameraPosition.xyz - worldPos, float3(0.0, 0.0, 1.0));
    float NdotV = saturate(dot(normalW, viewW));

    // Fresnel Schlick (F0 = 0.04 for water and wet asphalt) with roughness
    // from the puddle mask: puddles are mirrors, damp asphalt is rougher.
    float fresnel = 0.04 + 0.96 * pow(1.0 - NdotV, 5.0);
    float puddle = saturate(reflectMask);
    float reflectionRoughness = mix(0.42, 0.035, puddle);
    float roughnessFactor = saturate(1.0 - reflectionRoughness * 0.65);
    // M14: High tier raises the ocean and wet-street reflection weight.
    float m14ReflectBoost = 1.0 + saturate(frame.fogParams.y) * 0.35;
    if (frame.shadowParams.w > 0.5) {
        // M34 High: stronger wet-road and puddle mirror reflections.
        m14ReflectBoost *= 1.18;
        // M37: wet night streets mirror lamps and neon more clearly.
        m14ReflectBoost *= 1.0 + 0.22 * saturate(frame.cycleParams.x) * puddle;
    }
    float reflectionWeight = saturate(puddle * 1.15) * fresnel * roughnessFactor * 1.35 * postReflection * m14ReflectBoost;

    // Multiply ambient occlusion into the lit scene, add wet reflections and
    // HDR bloom, then apply auto exposure. AO never touches the sky because
    // sky pixels write 1.0. Neon bloom grows at night and in rain so signs
    // light the whole street.
    float night = saturate(frame.cycleParams.x);
    float rainAmt = saturate(frame.weatherParams.x);
    hdr += reflection * reflectionWeight;
    // M35 Phase 2: layered distance fog on medium/high only.
    if (m35Post.params1.x > 0.5) {
        float sceneDepth = depthTexture.sample(nearestSampler, uv).r;
        if (sceneDepth < 0.9999) {
            float4 wndc = float4(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, sceneDepth, 1.0);
            float4 wpos = frame.invViewProjection * wndc;
            float3 wp = wpos.xyz / max(wpos.w, 0.0001);
            float camDist = length(frame.cameraPosition.xyz - wp);
            float fogAmt = saturate((camDist - 55.0) / 155.0);
            fogAmt = fogAmt * fogAmt * (3.0 - 2.0 * fogAmt);
            float3 fogCol = mix(frame.fogColor.rgb, frame.hazeColor.rgb, saturate(frame.cycleParams.z * 2.0 + 0.25));
            hdr = mix(hdr, fogCol * (0.35 + 0.25 * frame.cycleParams.w), fogAmt * 0.38);
        }
        // Medium keeps the soft radial glow; High adds a restrained sun shaft.
        if (m35Post.params0.z > 0.001 && m35Post.params1.y > 0.5) {
            float3 sunW = normalize(frame.sunDirection.xyz);
            float4 sunClip = frame.viewProjection * float4(frame.cameraPosition.xyz + sunW * 80.0, 1.0);
            if (sunClip.w > 0.0001) {
                float2 sunUV = float2(sunClip.x / sunClip.w * 0.5 + 0.5, 0.5 - sunClip.y / sunClip.w * 0.5);
                float taps = clamp(m35Post.params0.w, 1.0, 10.0);
                float shaft = 0.0;
                for (int si = 1; si <= 10; ++si) {
                    if (float(si) > taps) { break; }
                    float t = float(si) / taps;
                    float2 p = clamp(mix(uv, sunUV, t * 0.55), float2(0.001), float2(0.999));
                    float dep = depthTexture.sample(nearestSampler, p).r;
                    shaft += step(0.9995, dep) * (1.0 - t * 0.7);
                }
                shaft /= taps;
                float sunFalloff = 1.0 - smoothstep(0.0, 0.55, length(uv - sunUV));
                hdr += float3(1.0, 0.74, 0.46) * shaft * sunFalloff * m35Post.params0.z * 0.85;
            }
        }
    }
    // M25 night bloom: smaller halo radius and a lower composite weight keep
    // lamp lenses small and lit sign text readable.
    hdr += bloom * max(frame.bloomParams.x, 0.0) * (0.70 + 0.10 * night + 0.04 * night * night + 0.12 * rainAmt);
    hdr += float3(0.52, 0.58, 0.78) * frame.weatherParams.w * 0.10;
    hdr *= exposure;

    float3 mapped = m23ToneMap(hdr);
    if (frame.shadowParams.w > 0.5) {
        // M34 medium/high: AgX tone mapping; Low keeps ACES (m23ToneMap).
        mapped = m34AgxToneMap(hdr);
    }

    // M9 sunset colour grade: a gentle warm lift when the sun is low.
    float sunset = saturate(1.0 - abs(frame.cycleParams.z) * 2.2) * (1.0 - night * 0.45);
    mapped = mix(mapped, mapped * float3(1.08, 0.965, 0.88), 0.32 * sunset);

    // M14 time-of-day colour grade and film-camera tone curve.
    float m14Warmth = clamp(frame.bloomParams.z * 4.0, -1.0, 1.0);
    float m14Filmic = saturate(frame.bloomParams.w);
    mapped = mix(mapped, mapped * float3(1.0 + 0.085 * m14Warmth, 1.0 + 0.025 * m14Warmth, 1.0 - 0.070 * m14Warmth),
                 abs(m14Warmth) * 0.55);
    float3 m14Clamped = saturate(mapped);
    float3 m14Curve = m14Clamped * m14Clamped * (3.0 - 2.0 * m14Clamped);
    mapped = mix(mapped, m14Curve, 0.10 * m14Filmic);

    // M9 vignette: soft corner falloff, always subtle.
    float2 centered = uv * 2.0 - 1.0;
    float radialSq = dot(centered, centered);
    float vignette = 1.0 - postVignette * 0.30 * pow(saturate(radialSq * 0.62), 1.35);
    mapped *= clamp(vignette, 0.40, 1.0);

    // M9 film grain: deterministic per pixel, temporal at 24 Hz. Set
    // postParams.x to zero to turn it off from Graphics settings.
    if (postGrain > 0.001) {
        float2 grainCell = floor(uv * float2(960.0, 540.0));
        float frameIndex = floor(frame.misc.x * 24.0);
        float grain = hash21(grainCell + float2(frameIndex * 13.7, frameIndex * 7.3 + 4.1)) - 0.5;
        float lumaWeight = 1.0 - 0.55 * dot(mapped, float3(0.2126, 0.7152, 0.0722));
        mapped += grain * 0.042 * postGrain * (0.55 + 0.45 * lumaWeight);
    }

    // EDR output: keep mid-tones at SDR white and let highlights rise smoothly
    // toward the display's current headroom. SDR output skips this step and
    // relies on ACES alone.
    float edrEnabled = frame.exposureParams.z;
    float headroom = max(frame.exposureParams.y, 1.0);
    if (edrEnabled > 0.5) {
        float highlight = smoothstep(0.55, 1.0, max(mapped.r, max(mapped.g, mapped.b)));
        mapped *= 1.0 + (headroom - 1.0) * highlight * 0.85;
    }

    return float4(max(mapped, float3(0.0)), 1.0);
}

// MARK: - M37 FXAA anti-aliasing (Medium/High/Ultra)

struct FXAAOut {
    float4 position [[position]];
    float2 uv;
};

vertex FXAAOut fxaaVertex(uint vertexID [[vertex_id]]) {
    FXAAOut out;
    float2 ndc = fullScreenNDC(vertexID);
    out.position = float4(ndc, 0.0, 1.0);
    out.uv = float2(ndc.x * 0.5 + 0.5, 0.5 - ndc.y * 0.5);
    return out;
}

static float fxaaLuma(float3 c) {
    return dot(c, float3(0.299, 0.587, 0.114));
}

/// Edge-directed FXAA blend on the tone-mapped LDR image. params.xy = 1/size,
/// params.z = enabled. Keeps text-free 3D edges crisp with fewer stair steps.
fragment float4 fxaaFragment(FXAAOut in [[stage_in]],
                             texture2d<float, access::sample> src [[texture(0)]],
                             constant float4 &params [[buffer(0)]]) {
    constexpr sampler fxaaSampler(coord::normalized, filter::linear, address::clamp_to_edge);
    float3 center = src.sample(fxaaSampler, in.uv).rgb;
    if (params.z < 0.5) { return float4(center, 1.0); }
    float2 texel = params.xy;
    float3 nw = src.sample(fxaaSampler, in.uv + float2(-1.0, -1.0) * texel).rgb;
    float3 ne = src.sample(fxaaSampler, in.uv + float2( 1.0, -1.0) * texel).rgb;
    float3 sw = src.sample(fxaaSampler, in.uv + float2(-1.0,  1.0) * texel).rgb;
    float3 se = src.sample(fxaaSampler, in.uv + float2( 1.0,  1.0) * texel).rgb;
    float lNW = fxaaLuma(nw);
    float lNE = fxaaLuma(ne);
    float lSW = fxaaLuma(sw);
    float lSE = fxaaLuma(se);
    float lM = fxaaLuma(center);
    float lMin = min(lM, min(min(lNW, lNE), min(lSW, lSE)));
    float lMax = max(lM, max(max(lNW, lNE), max(lSW, lSE)));
    if ((lMax - lMin) < max(0.0312, lMax * 0.125)) {
        return float4(center, 1.0);
    }
    float2 dir = float2(-((lNW + lNE) - (lSW + lSE)), (lNW + lSW) - (lNE + lSE));
    float dirReduce = max((lNW + lNE + lSW + lSE) * 0.03125, 1.0 / 128.0);
    float rcpDirMin = 1.0 / (min(abs(dir.x), abs(dir.y)) + dirReduce);
    dir = clamp(dir * rcpDirMin, float2(-8.0), float2(8.0)) * texel;
    float3 rgbA = 0.5 * (src.sample(fxaaSampler, in.uv + dir * (1.0 / 3.0 - 0.5)).rgb
                       + src.sample(fxaaSampler, in.uv + dir * (2.0 / 3.0 - 0.5)).rgb);
    float3 rgbB = rgbA * 0.5 + 0.25 * (src.sample(fxaaSampler, in.uv + dir * -0.5).rgb
                                     + src.sample(fxaaSampler, in.uv + dir * 0.5).rgb);
    float lB = fxaaLuma(rgbB);
    return float4((lB < lMin || lB > lMax) ? rgbA : rgbB, 1.0);
}

// MARK: - M35 Phase 2 GI kernels

kernel void m35GIKernel(texture2d<float, access::read> directTex [[texture(0)]],
                        depth2d<float, access::read> depthTex [[texture(1)]],
                        texture2d<float, access::write> giOut [[texture(2)]],
                        constant M35GIUniforms &u [[buffer(0)]],
                        uint2 gid [[thread_position_in_grid]]) {
    uint giW = uint(max(u.params0.z, 1.0));
    uint giH = uint(max(u.params0.w, 1.0));
    if (gid.x >= giW || gid.y >= giH) { return; }
    uint fullW = uint(max(u.params0.x, 1.0));
    uint fullH = uint(max(u.params0.y, 1.0));
    float2 uv = (float2(gid) + 0.5) / float2(float(giW), float(giH));
    uint2 fullPx = uint2(clamp(uv * float2(float(fullW), float(fullH)), float2(0.5), float2(float(fullW) - 1.5, float(fullH) - 1.5)));
    float centerD = depthTex.read(fullPx);
    int taps = clamp(int(u.params1.w), 1, 12);
    float radius = max(u.params1.y, 0.05);
    float3 acc = float3(0.0);
    float wsum = 0.0;
    for (int i = 0; i < 12; ++i) {
        if (i >= taps) { break; }
        float ang = 6.2831853 * float(i) / float(taps) + u.params1.x * 0.37 + float(gid.x % 5) * 0.19;
        float band = 0.45 + 0.55 * float(i % 3) * 0.5;
        float2 off = float2(cos(ang), sin(ang)) * radius * band;
        float2 suv = clamp(uv + off / float2(float(fullW), float(fullH)) * 12.0, float2(0.001), float2(0.999));
        uint2 sp = uint2(suv * float2(float(fullW), float(fullH)));
        sp = min(sp, uint2(fullW - 1, fullH - 1));
        float sd = depthTex.read(sp);
        float3 sc = min(directTex.read(sp).rgb, float3(1.6));
        float depthW = 1.0 - saturate(abs(sd - centerD) * 22.0);
        float lum = dot(sc, float3(0.25, 0.55, 0.20));
        float w = depthW * saturate(lum * 1.8 + 0.08);
        acc += sc * w;
        wsum += w;
    }
    float3 gi = wsum > 0.001 ? acc / wsum : float3(0.0);
    gi *= saturate(u.params1.z);
    gi = min(gi, float3(0.75));
    giOut.write(float4(gi, 1.0), gid);
}

kernel void m35GIBlurKernel(texture2d<float, access::read> src [[texture(0)]],
                            texture2d<float, access::write> dst [[texture(1)]],
                            constant M35GIUniforms &u [[buffer(0)]],
                            uint2 gid [[thread_position_in_grid]]) {
    uint giW = uint(max(u.params0.z, 1.0));
    uint giH = uint(max(u.params0.w, 1.0));
    if (gid.x >= giW || gid.y >= giH) { return; }
    float3 acc = float3(0.0);
    float wsum = 0.0;
    for (int dy = -2; dy <= 2; ++dy) {
        for (int dx = -2; dx <= 2; ++dx) {
            int2 p = int2(gid) + int2(dx, dy);
            int2 q = clamp(p, int2(0), int2(int(giW) - 1, int(giH) - 1));
            float w = (dx == 0 && dy == 0) ? 2.0 : ((abs(dx) <= 1 && abs(dy) <= 1) ? 1.0 : 0.5);
            acc += src.read(uint2(q)).rgb * w;
            wsum += w;
        }
    }
    dst.write(float4(acc / max(wsum, 0.001), 1.0), gid);
}

// MARK: - M34 blended glass pass

// Flag-32 car glass: tinted, Fresnel-weighted environment and city/neon
// reflection with alpha blending. Opaque pixels in the same prototype are
// discarded; depth test uses the loaded scene depth with depth write off.
fragment SceneOut m34GlassFragment(MeshOut in [[stage_in]],
                                 constant FrameUniforms &frame [[buffer(0)]],
                                 constant M34LightTable &m34Lights [[buffer(1)]],
                                 texturecube<float, access::sample> m23Environment [[texture(0)]]) {
    bool m35LensGlass = in.params.w > 33.5 && in.params.w < 34.5;
    // M35: flag-32 car glass is opaque in the mesh pass; this pass only
    // blends the flag-34 clear headlight lens.
    if (!m35LensGlass) {
        discard_fragment();
    }
    float3 wn = in.worldNormal;
    float wn2 = dot(wn, wn);
    float3 normal = wn2 > 1.0e-8 ? wn * rsqrt(wn2) : float3(0.0, 1.0, 0.0);
    float3 toCamera = frame.cameraPosition.xyz - in.worldPosition;
    float d2 = dot(toCamera, toCamera);
    float3 viewDir = d2 > 1.0e-8 ? toCamera * rsqrt(d2) : float3(0.0, 0.0, 1.0);
    float ndv = clamp(dot(normal, viewDir), 0.0, 1.0);
    float3 R = reflect(-viewDir, normal);
    float fres = 0.08 + 0.92 * pow(clamp(1.0 - ndv, 0.0, 1.0), 4.0);
    float night = clamp(frame.cycleParams.x, 0.0, 1.0);
    float3 skyCol = mix(frame.skyHorizonColor.rgb, frame.skyZenithColor.rgb, clamp(R.y, 0.0, 1.0));
    float horizon = clamp(1.0 - abs(R.y), 0.0, 1.0);
    float3 cityCol = float3(1.0, 0.62, 0.36) * (horizon * horizon) * (0.10 + 0.10 * night);
    SceneOut out;
    out.mask = float4(0.0);
    out.indirect = float4(0.0);
    if (m35LensGlass) {
        // M35 clear headlight lens: thin pale acrylic over the reflector
        // bowls. Low alpha keeps the bowls, bulb and LED visible.
        float3 lensTint = float3(0.64, 0.72, 0.80) * 0.055 + in.color * 0.04;
        float3 lensCol = lensTint + skyCol * (0.05 + 0.16 * fres) + cityCol * (0.04 + 0.10 * fres);
        lensCol = clamp(lensCol, float3(0.0), float3(0.46));
        float alpha = 0.26 + 0.20 * fres;
        out.color = float4(lensCol, alpha);
        return out;
    }
    // M34 reflective tinted glass: environment and city/neon reflection with
    // Fresnel-weighted alpha so windows read as glass instead of open holes.
    constexpr sampler envSampler(coord::normalized, filter::linear, mip_filter::linear, address::clamp_to_edge);
    float3 env = m23Environment.sample(envSampler, R, level(0.25)).rgb;
    float skyMix = saturate(R.y * 0.5 + 0.5);
    float neonBand = smoothstep(0.52, 0.95, sin(R.x * 8.0 + R.z * 5.5 + frame.misc.x * 0.25));
    float3 neonCol = mix(float3(1.0, 0.20, 0.62), float3(0.16, 0.72, 1.0), saturate(R.z * 0.5 + 0.5));
    float3 cityRefl = float3(1.0, 0.64, 0.34) * (horizon * horizon) * (0.35 + 0.45 * night)
                  + neonCol * (horizon * neonBand * (0.30 + 0.55 * night));
    float3 refl = env * (0.30 + 0.55 * fres) + skyCol * (0.16 * skyMix * (1.0 - 0.5 * night))
                + cityRefl * (0.38 + 0.55 * fres);
    float3 spec = float3(0.0);
    if (m34Lights.params.x > 0.5) {
        for (int li = 0; li < 16; ++li) {
            if (float(li) >= m34Lights.params.x) { break; }
            float4 lp = m34Lights.positions[li];
            float4 lc = m34Lights.colors[li];
            float radius = max(lp.w, 0.5);
            float3 delta = lp.xyz - in.worldPosition;
            float dist = length(delta);
            if (dist > radius) { continue; }
            float att = 1.0 - dist / radius;
            att = att * att;
            float3 H = normalize(delta / max(dist, 0.05) + viewDir);
            float s = pow(saturate(dot(normal, H)), 96.0);
            spec += lc.rgb * (lc.w * att * s);
        }
    }
    // M35: darker, mostly opaque tinted glass so cabins read as solid closed
    // bodies and seats stay hidden; Fresnel keeps reflections at the edges.
    float3 tint = in.color * 0.50;
    float3 color = tint + refl * (0.16 + 0.28 * fres) + spec * 0.40;
    color = min(color, float3(0.85));
    float alpha = clamp(0.74 + 0.20 * fres + 0.05 * smoothstep(0.35, 0.0, ndv), 0.70, 0.94);
    out.color = float4(color, alpha);
    return out;
}

// MARK: - M34 soft smoke billboards

static float m34SmokeHash(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

static float m34SmokeNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = m34SmokeHash(i);
    float b = m34SmokeHash(i + float2(1.0, 0.0));
    float c = m34SmokeHash(i + float2(0.0, 1.0));
    float d = m34SmokeHash(i + float2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vertex M34SmokeOut m34SmokeVertex(uint vertexID [[vertex_id]],
                                  uint instanceID [[instance_id]],
                                  constant FrameUniforms &frame [[buffer(0)]],
                                  constant M34SmokePuff *puffs [[buffer(1)]]) {
    constexpr float2 corners[6] = {
        float2(-1.0, -1.0), float2(1.0, -1.0), float2(1.0, 1.0),
        float2(-1.0, -1.0), float2(1.0, 1.0), float2(-1.0, 1.0)
    };
    M34SmokePuff p = puffs[instanceID];
    float2 corner = corners[vertexID % 6u];
    float seed = p.params.w;
    float rot = p.params.x + seed * 0.7;
    float2 rc = float2(corner.x * cos(rot) - corner.y * sin(rot), corner.x * sin(rot) + corner.y * cos(rot));
    float size = p.centerSize.w * 1.15;
    // Slight camera-facing squash so puffs feel volumetric, not flat cards.
    float3 right = normalize(frame.cameraRight.xyz);
    float3 up = normalize(frame.cameraUp.xyz);
    float3 world = p.centerSize.xyz + right * (rc.x * size) + up * (rc.y * size * 0.92);
    M34SmokeOut out;
    out.position = frame.viewProjection * float4(world, 1.0);
    out.uv = corner;
    out.colorOpacity = p.colorOpacity;
    out.params = p.params;
    out.worldPos = world;
    return out;
}

fragment SceneOut m34SmokeFragment(M34SmokeOut in [[stage_in]],
                                  constant FrameUniforms &frame [[buffer(0)]]) {
    // Drawn in the opaque scene pass after glass/rain: the hardware depth
    // test handles occlusion and soft radial alpha hides intersections.
    float2 q = in.uv;
    float r = length(q);
    if (r >= 1.0) {
        discard_fragment();
    }
    // Soft radial falloff + slow wispy noise from the billboard UV only.
    float radial = pow(saturate(1.0 - r), 1.10);
    float2 noiseUV = q * 2.1 + float2(0.37, 0.61);
    float n = m34SmokeNoise(noiseUV) * 0.62 + m34SmokeNoise(noiseUV * 2.3 + 4.7) * 0.38;
    float wisp = 0.55 + 0.45 * clamp(n, 0.0, 1.0);
    // Grey-white gradient: lighter top, cooler grey underside.
    float vertical = saturate(q.y * 0.5 + 0.5);
    float3 grey = mix(float3(0.42, 0.44, 0.47), float3(0.64, 0.65, 0.63), vertical);
    // Low emission only: linear values stay well under the bloom threshold so
    // day smoke reads as grey billows and night smoke never blows out white/red.
    float night = saturate(frame.cycleParams.x);
    float3 lit = grey * (0.95 + 0.06 * night);
    lit += grey * float3(0.05, 0.04, 0.03) * night * (1.0 - vertical);
    lit = clamp(lit, float3(0.24, 0.25, 0.27), float3(0.66, 0.66, 0.64));
    float alpha = 0.52 * radial * wisp;
    alpha = clamp(alpha, 0.0, 0.44);
    SceneOut out;
    out.color = float4(lit, alpha);
    out.mask = float4(0.0);
    out.indirect = float4(0.0);
    return out;
}
