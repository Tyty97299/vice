#include <metal_stdlib>
using namespace metal;

// Keep this layout in lockstep with SceneUniforms in Renderer.swift.
// 2 matrices (128 bytes) + 11 float4 fields (176 bytes) = 304 bytes.
struct SceneUniforms {
    float4x4 viewProjection;
    float4x4 model;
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
    // x = elapsed seconds, y = tan(fovY / 2), z = aspect, w = exposure
    float4 misc;
};

// Keep in lockstep with MeshVertex in ProceduralMesh.swift (64 bytes).
struct MeshVertex {
    float3 position;
    float3 normal;
    float3 color;
    float4 params; // x metallic, y roughness, z emissive strength, w reserved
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
};

static float2 fullScreenNDC(uint vertexID) {
    uint x = (vertexID << 1) & 2u;
    uint y = vertexID & 2u;
    return float2(static_cast<float>(x), static_cast<float>(y)) * 2.0 - 1.0;
}

// MARK: - Sky

vertex FullScreenOut skyVertex(uint vertexID [[vertex_id]]) {
    FullScreenOut out;
    out.ndc = fullScreenNDC(vertexID);
    out.position = float4(out.ndc, 0.0, 1.0);
    return out;
}

fragment float4 skyFragment(FullScreenOut in [[stage_in]],
                            constant SceneUniforms &scene [[buffer(0)]]) {
    float tanHalfFov = scene.misc.y;
    float aspect = scene.misc.z;

    float3 dir = normalize(scene.cameraForward.xyz
                           + scene.cameraRight.xyz * (in.ndc.x * aspect * tanHalfFov)
                           + scene.cameraUp.xyz * (in.ndc.y * tanHalfFov));
    float y = dir.y;
    float3 sunDir = normalize(scene.sunDirection.xyz);

    // Upper sky: hot horizon, magenta middle, deep indigo zenith. Values are
    // scene-linear HDR so the tone mapper has real headroom to work with.
    float3 horizonColor = float3(1.14, 0.31, 0.145);
    float3 middleColor = float3(0.46, 0.07, 0.36);
    float3 zenithColor = float3(0.018, 0.028, 0.145);
    float3 color = mix(horizonColor, middleColor, smoothstep(0.0, 0.19, y));
    color = mix(color, zenithColor, smoothstep(0.12, 0.64, y));

    // Broad warm bloom around the sun.
    float sunDot = saturate(dot(dir, sunDir));
    color += float3(1.0, 0.30, 0.12) * pow(sunDot, 5.0) * 0.28;
    color += float3(1.0, 0.52, 0.22) * pow(sunDot, 42.0) * 0.60;

    // Retro sun disc with horizontal cut bands in the lower half.
    float sunRadius = 0.108;
    float cosRadius = cos(sunRadius);
    float disc = smoothstep(cosRadius, cosRadius + 0.0012, dot(dir, sunDir));
    float relY = (y - sunDir.y) / sunRadius;
    float depth = -relY;
    float gap = smoothstep(0.27, 0.32, depth) * (1.0 - smoothstep(0.37, 0.42, depth));
    gap += smoothstep(0.50, 0.56, depth) * (1.0 - smoothstep(0.63, 0.69, depth));
    gap += smoothstep(0.76, 0.82, depth) * (1.0 - smoothstep(0.90, 1.02, depth));
    float sunShape = disc * (1.0 - saturate(gap));
    float3 sunLow = float3(4.6, 1.20, 0.46);
    float3 sunHigh = float3(5.0, 3.10, 1.05);
    float3 sunColor = mix(sunLow, sunHigh, smoothstep(-0.85, 0.65, relY));
    color += sunColor * sunShape;

    // Calm ocean below the horizon with a broken sun reflection.
    float oceanMask = 1.0 - smoothstep(-0.018, 0.012, y);
    float3 oceanNear = float3(0.095, 0.050, 0.155);
    float3 oceanFar = float3(0.010, 0.016, 0.048);
    float oceanDepth = 1.0 - smoothstep(-0.42, 0.0, y);
    float3 ocean = mix(oceanNear, oceanFar, oceanDepth);

    float3 reflected = normalize(float3(dir.x, -dir.y, dir.z));
    float glint = saturate(dot(reflected, sunDir));
    ocean += float3(1.80, 0.62, 0.24) * pow(glint, 46.0) * 1.15;
    ocean += float3(1.0, 0.34, 0.15) * pow(glint, 7.0) * 0.12;

    float ripple = 0.5 + 0.5 * sin(dir.x * 140.0 + sin(y * 210.0));
    ocean += float3(1.0, 0.42, 0.20) * pow(glint, 18.0) * ripple * 0.16;
    color = mix(color, ocean, oceanMask);

    // Warm haze right at the horizon line.
    float haze = exp(-abs(y) * 46.0);
    color += float3(1.0, 0.42, 0.20) * haze * 0.32;
    return float4(color, 1.0);
}

// MARK: - PBR mesh

#define VICE_PI 3.14159265359

vertex MeshOut meshVertex(uint vertexID [[vertex_id]],
                          device const MeshVertex *vertices [[buffer(0)]],
                          constant SceneUniforms &scene [[buffer(1)]]) {
    MeshVertex vertex = vertices[vertexID];
    float4 worldPosition = scene.model * float4(vertex.position, 1.0);
    float4 worldNormal = scene.model * float4(vertex.normal, 0.0);

    MeshOut out;
    out.position = scene.viewProjection * worldPosition;
    out.worldPosition = worldPosition.xyz;
    out.worldNormal = worldNormal.xyz;
    out.color = vertex.color;
    out.params = vertex.params;
    return out;
}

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

fragment float4 meshFragment(MeshOut in [[stage_in]],
                             constant SceneUniforms &scene [[buffer(0)]]) {
    float3 normal = normalize(in.worldNormal);
    float3 toCamera = scene.cameraPosition.xyz - in.worldPosition;
    float3 viewDir = toCamera / max(length(toCamera), 1.0e-5);
    float NdotV = saturate(dot(normal, viewDir));
    float NdotVClamped = max(NdotV, 1.0e-4);

    float3 baseColor = in.color;
    float metallic = saturate(in.params.x);
    float roughness = clamp(in.params.y, 0.045, 1.0);
    float emissiveStrength = max(in.params.z, 0.0);

    float3 F0 = mix(float3(0.04), baseColor, metallic);
    float3 diffuseColor = baseColor * (1.0 - metallic);

    // Warm key light from the front-left and the sunset rim from behind.
    float3 color = evaluateDirectLight(
        normal, viewDir, F0, diffuseColor, roughness, NdotVClamped,
        normalize(scene.keyLightDirection.xyz), scene.keyLightColor.rgb
    );
    color += evaluateDirectLight(
        normal, viewDir, F0, diffuseColor, roughness, NdotVClamped,
        normalize(scene.sunDirection.xyz), scene.rimLightColor.rgb
    );

    // Hemisphere ambient for the diffuse response.
    float hemisphere = normal.y * 0.5 + 0.5;
    float3 ambient = mix(scene.groundAmbient.rgb, scene.skyAmbient.rgb, hemisphere);

    // Roughness-aware Fresnel for ambient specular.
    float3 fresnel = F0 + (max(float3(1.0 - roughness), F0) - F0) * pow(1.0 - NdotV, 5.0);
    float3 diffuseAmbient = (float3(1.0) - fresnel) * diffuseColor;
    color += diffuseAmbient * ambient;

    // A compact analytic environment reflection. The real renderer replaces
    // this with probes, SSR, and hardware ray-traced reflections on A17 Pro.
    float3 reflectionDir = reflect(-viewDir, normal);
    float envBlend = saturate(reflectionDir.y * 0.5 + 0.5);
    float3 envColor = mix(scene.groundAmbient.rgb, scene.skyAmbient.rgb, envBlend) * 1.35;
    envColor += float3(1.0, 0.35, 0.18) * pow(1.0 - abs(reflectionDir.y), 5.0) * 0.45;
    color += envColor * fresnel * (1.0 - roughness * 0.75);

    // Neon belts and the tower crown.
    color += baseColor * emissiveStrength;

    return float4(color, 1.0);
}

// MARK: - Tone mapping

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

fragment float4 toneMapFragment(FullScreenOut in [[stage_in]],
                                constant SceneUniforms &scene [[buffer(0)]],
                                texture2d<float> sceneTexture [[texture(0)]]) {
    constexpr sampler sceneSampler(coord::normalized,
                                   address::clamp_to_edge,
                                   filter::linear);

    // NDC y is up, while Metal texture v is down. Flip v to read the scene
    // texture upright.
    float2 uv = float2(in.ndc.x * 0.5 + 0.5, 0.5 - in.ndc.y * 0.5);
    float3 hdr = sceneTexture.sample(sceneSampler, uv).rgb;
    hdr *= max(scene.misc.w, 0.01);
    float3 mapped = acesToneMap(hdr);
    return float4(mapped, 1.0);
}
