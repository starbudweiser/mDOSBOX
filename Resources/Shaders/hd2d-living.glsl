#version 330 core

/*

#pragma name        Main_Pass1
#pragma output_size Viewport

#pragma force_single_scan       on
#pragma force_no_pixel_doubling on

*/

// mDOSBOX / mSCUMM Portable Shader — HD-2D Lumière Vivante (normales Sobel + bloom + DoF)

#if defined(VERTEX)

layout(location = 0) in vec2 a_position;
out vec2 v_uv;

void main()
{
    gl_Position = vec4(a_position, 0.0, 1.0);
    v_uv = vec2(a_position.x + 1.0, a_position.y + 1.0) * 0.5;
}

#elif defined(FRAGMENT)

in vec2 v_uv;
out vec4 FragColor;

uniform vec2 INPUT_SIZE_0;
uniform sampler2D INPUT_TEXTURE_0;

float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }
vec3 toLinear(vec3 c) { return pow(max(c, vec3(0.0)), vec3(2.2)); }
vec3 toSRGB(vec3 c) { return pow(max(c, vec3(0.0)), vec3(1.0 / 2.2)); }

vec2 clampUV(vec2 uv) {
    vec2 halfPx = 0.5 / max(INPUT_SIZE_0, vec2(1.0));
    return clamp(uv, halfPx, vec2(1.0) - halfPx);
}

float estimateDepth(vec2 uv, vec3 baseCol) {
    vec2 px = 1.0 / max(INPUT_SIZE_0, vec2(1.0));
    float lc = luma(baseCol);
    float lx = abs(luma(texture(INPUT_TEXTURE_0, clampUV(uv + vec2(px.x * 2.0, 0.0))).rgb) - lc);
    float ly = abs(luma(texture(INPUT_TEXTURE_0, clampUV(uv + vec2(0.0, px.y * 2.0))).rgb) - lc);
    float detail = clamp((lx + ly) * 2.4, 0.0, 1.0);
    // OpenGL V=0 bas / V=1 haut
    float yFromTop = 1.0 - uv.y;
    float vertical = smoothstep(0.05, 0.72, yFromTop);
    float skyHint = smoothstep(0.45, 0.10, yFromTop) * smoothstep(0.35, 0.75, baseCol.b - 0.35 * baseCol.r);
    return clamp(vertical * 0.68 + detail * 0.28 + 0.08 - skyHint * 0.35, 0.05, 0.98);
}

void main()
{
    vec2 px = 1.0 / max(INPUT_SIZE_0, vec2(1.0));
    float yFromTop = 1.0 - v_uv.y;
    float sceneMask = 1.0 - smoothstep(0.68, 0.76, yFromTop);

    vec3 col = texture(INPUT_TEXTURE_0, clampUV(v_uv)).rgb;
    float depth = estimateDepth(v_uv, col);

    float bgBlur = smoothstep(0.34, 0.08, depth) * sceneMask * 0.40;
    if (bgBlur > 0.02) {
        vec2 bPx = px * 1.45;
        vec3 blurSum = texture(INPUT_TEXTURE_0, clampUV(v_uv + vec2(-bPx.x, -bPx.y))).rgb
                     + texture(INPUT_TEXTURE_0, clampUV(v_uv + vec2( bPx.x, -bPx.y))).rgb
                     + texture(INPUT_TEXTURE_0, clampUV(v_uv + vec2(-bPx.x,  bPx.y))).rgb
                     + texture(INPUT_TEXTURE_0, clampUV(v_uv + vec2( bPx.x,  bPx.y))).rgb;
        col = mix(col, blurSum * 0.25, bgBlur);
    }

    float lL = luma(texture(INPUT_TEXTURE_0, clampUV(v_uv + vec2(-px.x, 0.0))).rgb);
    float lR = luma(texture(INPUT_TEXTURE_0, clampUV(v_uv + vec2( px.x, 0.0))).rgb);
    float lU = luma(texture(INPUT_TEXTURE_0, clampUV(v_uv + vec2(0.0,  px.y))).rgb);
    float lD = luma(texture(INPUT_TEXTURE_0, clampUV(v_uv + vec2(0.0, -px.y))).rgb);
    vec3 normal = normalize(vec3((lL - lR) * 2.2, (lU - lD) * 2.2, 0.62));

    vec3 bloomAccum = vec3(0.0);
    vec2 lightVec = vec2(0.0);
    vec3 lightCol = vec3(0.0);
    float lightWeight = 0.0;

    for (int i = 0; i < 8; ++i) {
        float ang = float(i) * 0.78539816;
        vec2 dir = vec2(cos(ang), sin(ang));
        vec3 s1 = texture(INPUT_TEXTURE_0, clampUV(v_uv + dir * px * 5.0)).rgb;
        vec3 s2 = texture(INPUT_TEXTURE_0, clampUV(v_uv + dir * px * 13.0)).rgb;
        float em1 = smoothstep(0.68, 0.96, max(luma(s1), max(s1.r, s1.g) * 0.92));
        float em2 = smoothstep(0.70, 0.97, max(luma(s2), max(s2.r, s2.g) * 0.92));
        bloomAccum += s1 * em1 * 0.65 + s2 * em2 * 0.35;
        float w = em1 * 0.7 + em2 * 0.3;
        lightVec += dir * w;
        lightCol += (s1 * em1 + s2 * em2 * 0.5);
        lightWeight += w;
    }
    bloomAccum /= 8.0;

    vec3 linCol = toLinear(col);
    if (lightWeight > 0.02) {
        vec3 normLightDir = normalize(vec3(lightVec, 0.45 * lightWeight + 0.25));
        float ndotl = max(dot(normal, normLightDir), 0.0);
        vec3 avgLight = lightCol / max(lightWeight, 0.001);
        float relightStrength = min(lightWeight * 0.24, 0.38) * sceneMask;
        linCol += linCol * avgLight * (0.35 + 0.85 * ndotl) * relightStrength;
    }

    linCol += toLinear(bloomAccum) * 0.30 * (0.35 + 0.65 * sceneMask);
    float atmo = smoothstep(0.28, 0.05, depth) * sceneMask * 0.07;
    linCol = mix(linCol, linCol * vec3(0.92, 0.97, 1.08) + vec3(0.012, 0.018, 0.028), atmo);

    vec3 mapped = (linCol * (2.51 * linCol + 0.03)) / (linCol * (2.43 * linCol + 0.59) + 0.14);
    vec3 finalCol = mix(toSRGB(linCol), toSRGB(mapped), 0.42 * sceneMask);

    vec2 vPos = v_uv - vec2(0.5);
    float vig = 1.0 - dot(vPos, vPos) * 0.22 * sceneMask;
    finalCol *= clamp(vig, 0.82, 1.0);

    FragColor = vec4(clamp(finalCol, 0.0, 1.0), 1.0);
}

#endif
