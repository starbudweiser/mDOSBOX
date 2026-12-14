#version 330 core

/*

#pragma name        Main_Pass1
#pragma output_size Viewport

#pragma force_single_scan       on
#pragma force_no_pixel_doubling on

*/

// mDOSBOX / mSCUMM Portable Shader — HD-2D Lumière Vivante (Tilt-Shift Diorama + Bloom cinématique + Rim-Light)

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

void main()
{
    vec2 px = 1.0 / max(INPUT_SIZE_0, vec2(1.0));
    float yFromTop = 1.0 - v_uv.y;
    float sceneMask = 1.0 - smoothstep(0.76, 0.86, yFromTop);

    vec3 col = texture(INPUT_TEXTURE_0, clampUV(v_uv)).rgb;

    float focusDist = abs(yFromTop - 0.52);
    float tiltBlur = smoothstep(0.16, 0.48, focusDist) * sceneMask * 0.78;
    if (tiltBlur > 0.02) {
        vec3 bokeh = vec3(0.0);
        float rad = 2.6 * tiltBlur + 0.8;
        for (int i = 0; i < 8; ++i) {
            float a = float(i) * 0.78539816;
            bokeh += texture(INPUT_TEXTURE_0, clampUV(v_uv + vec2(cos(a), sin(a)) * px * rad)).rgb;
        }
        col = mix(col, bokeh / 8.0, tiltBlur);
    }

    float lL = luma(texture(INPUT_TEXTURE_0, clampUV(v_uv + vec2(-px.x, 0.0))).rgb);
    float lR = luma(texture(INPUT_TEXTURE_0, clampUV(v_uv + vec2( px.x, 0.0))).rgb);
    float lU = luma(texture(INPUT_TEXTURE_0, clampUV(v_uv + vec2(0.0,  px.y))).rgb);
    float lD = luma(texture(INPUT_TEXTURE_0, clampUV(v_uv + vec2(0.0, -px.y))).rgb);
    vec3 normal = normalize(vec3((lL - lR) * 2.8, (lU - lD) * 2.8, 0.52));

    vec3 bloomAccum = vec3(0.0);
    vec2 lightVec = vec2(0.0);
    vec3 lightCol = vec3(0.0);
    float lightWeight = 0.0;

    for (int i = 0; i < 8; ++i) {
        float ang = float(i) * 0.78539816;
        vec2 dir = vec2(cos(ang), sin(ang));
        vec3 s1 = texture(INPUT_TEXTURE_0, clampUV(v_uv + dir * px * 5.0)).rgb;
        vec3 s2 = texture(INPUT_TEXTURE_0, clampUV(v_uv + dir * px * 14.0)).rgb;
        float em1 = smoothstep(0.42, 0.90, max(luma(s1), max(s1.r, s1.g) * 0.95));
        float em2 = smoothstep(0.46, 0.92, max(luma(s2), max(s2.r, s2.g) * 0.95));
        bloomAccum += s1 * em1 * 0.65 + s2 * em2 * 0.35;
        float w = em1 * 0.7 + em2 * 0.3;
        lightVec += dir * w;
        lightCol += (s1 * em1 + s2 * em2 * 0.5);
        lightWeight += w;
    }
    bloomAccum /= 8.0;

    vec3 linCol = toLinear(col);
    if (lightWeight > 0.01) {
        vec3 normLightDir = normalize(vec3(lightVec, 0.40 * lightWeight + 0.25));
        float ndotl = max(dot(normal, normLightDir), 0.0);
        vec3 avgLight = lightCol / max(lightWeight, 0.001);
        linCol += linCol * avgLight * (0.45 + 1.15 * ndotl) * min(lightWeight * 0.34, 0.58) * sceneMask;
    }

    float sunRim = max(dot(normal, normalize(vec3(0.6, 0.6, 0.45))), 0.0);
    linCol += linCol * vec3(1.18, 0.96, 0.74) * pow(sunRim, 2.0) * 0.26 * sceneMask;
    linCol += toLinear(bloomAccum) * 0.78 * (0.45 + 0.55 * sceneMask);

    float atmo = smoothstep(0.32, 0.04, yFromTop) * sceneMask * 0.16;
    linCol = mix(linCol, linCol * vec3(0.86, 0.94, 1.14) + vec3(0.015, 0.024, 0.045), atmo);

    vec3 mapped = (linCol * (2.51 * linCol + 0.03)) / (linCol * (2.43 * linCol + 0.59) + 0.14);
    vec3 finalCol = mix(toSRGB(linCol), toSRGB(mapped), 0.72 * sceneMask);

    vec2 vPos = v_uv - vec2(0.5);
    float vig = 1.0 - dot(vPos, vPos) * 0.38 * sceneMask;
    finalCol *= clamp(vig, 0.72, 1.0);
    FragColor = vec4(clamp(finalCol, 0.0, 1.0), 1.0);
}

#endif
