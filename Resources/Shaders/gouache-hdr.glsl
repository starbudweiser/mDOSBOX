#version 330 core

/*

#pragma name        Main_Pass1
#pragma output_size Viewport

#pragma force_single_scan       on
#pragma force_no_pixel_doubling on

*/

// mDOSBOX / mSCUMM Portable Shader — Gouache HDR (dédithering chromatique directionnel + vibrance)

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

vec3 sampleGouache(vec2 uv) {
    vec2 px = 1.0 / max(INPUT_SIZE_0, vec2(1.0));
    vec3 c  = texture(INPUT_TEXTURE_0, clampUV(uv)).rgb;
    vec3 l  = texture(INPUT_TEXTURE_0, clampUV(uv + vec2(-px.x, 0.0))).rgb;
    vec3 r  = texture(INPUT_TEXTURE_0, clampUV(uv + vec2( px.x, 0.0))).rgb;
    vec3 u  = texture(INPUT_TEXTURE_0, clampUV(uv + vec2(0.0, -px.y))).rgb;
    vec3 d  = texture(INPUT_TEXTURE_0, clampUV(uv + vec2(0.0,  px.y))).rgb;
    vec3 ul = texture(INPUT_TEXTURE_0, clampUV(uv + vec2(-px.x, -px.y))).rgb;
    vec3 ur = texture(INPUT_TEXTURE_0, clampUV(uv + vec2( px.x, -px.y))).rgb;
    vec3 dl = texture(INPUT_TEXTURE_0, clampUV(uv + vec2(-px.x,  px.y))).rgb;
    vec3 dr = texture(INPUT_TEXTURE_0, clampUV(uv + vec2( px.x,  px.y))).rgb;

    float pairLR = length(l - r);
    float pairUD = length(u - d);
    float diagA  = length(ul - dr);
    float diagB  = length(ur - dl);
    float diffC  = length(c - 0.5 * (l + r)) + length(c - 0.5 * (u + d));

    float checker = smoothstep(0.22, 0.03, pairLR)
                  * smoothstep(0.22, 0.03, pairUD)
                  * smoothstep(0.03, 0.14, diffC)
                  * smoothstep(0.75, 0.25, diffC);

    float horizDither = smoothstep(0.14, 0.02, pairLR)
                      * smoothstep(0.04, 0.16, length(c - 0.5 * (l + r)))
                      * smoothstep(0.55, 0.18, length(c - 0.5 * (l + r)));
    float vertDither  = smoothstep(0.14, 0.02, pairUD)
                      * smoothstep(0.04, 0.16, length(c - 0.5 * (u + d)))
                      * smoothstep(0.55, 0.18, length(c - 0.5 * (u + d)));

    vec3 linC    = toLinear(c);
    vec3 linLR   = 0.5 * (toLinear(l) + toLinear(r));
    vec3 linUD   = 0.5 * (toLinear(u) + toLinear(d));
    vec3 linDiag = 0.25 * (toLinear(ul) + toLinear(ur) + toLinear(dl) + toLinear(dr));

    vec3 blended = linC;
    blended = mix(blended, 0.5 * linC + 0.25 * linLR + 0.25 * linUD, checker * 0.92);
    blended = mix(blended, 0.5 * blended + 0.5 * linLR, horizDither * (1.0 - checker) * 0.72);
    blended = mix(blended, 0.5 * blended + 0.5 * linUD, vertDither  * (1.0 - checker) * 0.72);

    float localContrast = max(max(pairLR, pairUD), max(diagA, diagB));
    float softDiag = smoothstep(0.28, 0.08, min(diagA, diagB))
                   * smoothstep(0.45, 0.12, localContrast);
    blended = mix(blended, 0.78 * blended + 0.22 * linDiag, softDiag * 0.45);

    vec3 outCol = toSRGB(blended);
    float lum = luma(outCol);
    float maxC = max(outCol.r, max(outCol.g, outCol.b));
    float minC = min(outCol.r, min(outCol.g, outCol.b));
    float sat = (maxC - minC) / (maxC + 0.001);
    float vibranceBoost = (1.0 - sat) * 0.16 * smoothstep(0.04, 0.22, lum) * smoothstep(0.98, 0.72, lum);
    outCol = mix(vec3(lum), outCol, 1.0 + vibranceBoost);
    outCol = clamp(outCol * (1.03 - 0.04 * lum), 0.0, 1.0);

    vec2 gPos = uv * INPUT_SIZE_0 * 1.37;
    float grain = fract(sin(dot(floor(gPos), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
    outCol += grain * 0.009 * smoothstep(0.06, 0.30, lum);
    return clamp(outCol, 0.0, 1.0);
}

void main()
{
    FragColor = vec4(sampleGouache(v_uv), 1.0);
}

#endif
