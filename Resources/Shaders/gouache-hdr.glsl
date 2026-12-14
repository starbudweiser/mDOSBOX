#version 330 core

/*

#pragma name        Main_Pass1
#pragma output_size Viewport

#pragma force_single_scan       on
#pragma force_no_pixel_doubling on

*/

// mDOSBOX / mSCUMM Portable Shader — Gouache HDR (Kuwahara 4 quadrants + contours encre + vibrance)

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

vec2 clampUV(vec2 uv) {
    vec2 halfPx = 0.5 / max(INPUT_SIZE_0, vec2(1.0));
    return clamp(uv, halfPx, vec2(1.0) - halfPx);
}

vec3 sampleGouache(vec2 uv) {
    vec2 px = 1.0 / max(INPUT_SIZE_0, vec2(1.0));
    vec3 orig = texture(INPUT_TEXTURE_0, clampUV(uv)).rgb;

    vec3 m[4];
    vec3 s[4];
    for (int k = 0; k < 4; ++k) {
        m[k] = vec3(0.0);
        s[k] = vec3(0.0);
    }

    for (int j = -2; j <= 0; ++j) {
        for (int i = -2; i <= 0; ++i) {
            vec3 c0 = texture(INPUT_TEXTURE_0, clampUV(uv + vec2(float(i), float(j)) * px)).rgb;
            m[0] += c0; s[0] += c0 * c0;
            vec3 c1 = texture(INPUT_TEXTURE_0, clampUV(uv + vec2(float(-i), float(j)) * px)).rgb;
            m[1] += c1; s[1] += c1 * c1;
            vec3 c2 = texture(INPUT_TEXTURE_0, clampUV(uv + vec2(float(i), float(-j)) * px)).rgb;
            m[2] += c2; s[2] += c2 * c2;
            vec3 c3 = texture(INPUT_TEXTURE_0, clampUV(uv + vec2(float(-i), float(-j)) * px)).rgb;
            m[3] += c3; s[3] += c3 * c3;
        }
    }

    float minVar = 1e6;
    vec3 kuwahara = orig;
    for (int k = 0; k < 4; ++k) {
        vec3 mean = m[k] / 9.0;
        vec3 variance = abs(s[k] / 9.0 - mean * mean);
        float v = variance.r + variance.g + variance.b;
        if (v < minVar) {
            minVar = v;
            kuwahara = mean;
        }
    }

    float lL = luma(texture(INPUT_TEXTURE_0, clampUV(uv + vec2(-px.x, 0.0))).rgb);
    float lR = luma(texture(INPUT_TEXTURE_0, clampUV(uv + vec2( px.x, 0.0))).rgb);
    float lU = luma(texture(INPUT_TEXTURE_0, clampUV(uv + vec2(0.0,  px.y))).rgb);
    float lD = luma(texture(INPUT_TEXTURE_0, clampUV(uv + vec2(0.0, -px.y))).rgb);
    float edge = clamp(length(vec2(lL - lR, lU - lD)) * 2.2, 0.0, 1.0);
    float ink = smoothstep(0.32, 0.85, edge) * 0.34;

    float textSharp = smoothstep(0.65, 0.92, max(abs(luma(orig) - lL), abs(luma(orig) - lU)));
    vec3 painted = mix(kuwahara, orig, textSharp * 0.55);
    painted *= (1.0 - ink * (1.0 - textSharp * 0.7));

    float lum = luma(painted);
    float maxC = max(painted.r, max(painted.g, painted.b));
    float minC = min(painted.r, min(painted.g, painted.b));
    float sat = (maxC - minC) / (maxC + 0.001);
    float vibrance = (1.0 - sat) * 0.42 + 0.14;
    painted = mix(vec3(lum), painted, 1.0 + vibrance);
    painted = pow(clamp(painted, 0.0, 1.0), vec3(0.94));
    painted *= vec3(1.02, 1.00, 0.96);

    vec2 gPos = uv * INPUT_SIZE_0 * 1.15;
    float grain = fract(sin(dot(floor(gPos), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
    painted += grain * 0.018 * smoothstep(0.04, 0.25, lum);
    return clamp(painted, 0.0, 1.0);
}

void main()
{
    FragColor = vec4(sampleGouache(v_uv), 1.0);
}

#endif
