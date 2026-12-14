#version 330 core

/*

#pragma name        Main_Pass1
#pragma output_size Viewport

#pragma force_single_scan       on
#pragma force_no_pixel_doubling on

*/

// mDOSBOX Shader — Restauration VGA 24-bit (De-Dither sélectif 2x2 + Texte net + Trinitron)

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
uniform vec2 OUTPUT_SIZE;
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
    // Sub-pixel sharp-bilinear 4:3 anti-moiré
    vec2 prescale = max(ceil(OUTPUT_SIZE / max(INPUT_SIZE_0, vec2(1.0))), vec2(1.0));
    vec2 texelCoord = v_uv * INPUT_SIZE_0;
    vec2 floored = floor(texelCoord);
    vec2 frac = fract(texelCoord) - vec2(0.5);
    vec2 region = vec2(0.5) - vec2(0.5) / prescale;
    vec2 sharpUV = clampUV((floored + (frac - clamp(frac, -region, region)) * prescale + vec2(0.5)) * px);

    vec3 c  = texture(INPUT_TEXTURE_0, sharpUV).rgb;
    vec3 l  = texture(INPUT_TEXTURE_0, clampUV(sharpUV + vec2(-px.x, 0.0))).rgb;
    vec3 r  = texture(INPUT_TEXTURE_0, clampUV(sharpUV + vec2( px.x, 0.0))).rgb;
    vec3 u  = texture(INPUT_TEXTURE_0, clampUV(sharpUV + vec2(0.0, -px.y))).rgb;
    vec3 d  = texture(INPUT_TEXTURE_0, clampUV(sharpUV + vec2(0.0,  px.y))).rgb;

    // Détection stricte de damier 2x2 (protège les polices 8x8 à fort contraste)
    float pairLR = length(l - r);
    float pairUD = length(u - d);
    float diffC  = length(c - 0.5 * (l + r)) + length(c - 0.5 * (u + d));
    float textLock = smoothstep(0.58, 0.28, max(abs(luma(c) - luma(l)), abs(luma(c) - luma(u))));
    float checker = smoothstep(0.18, 0.02, pairLR)
                  * smoothstep(0.18, 0.02, pairUD)
                  * smoothstep(0.03, 0.14, diffC)
                  * textLock;

    vec3 linC = toLinear(c);
    vec3 linAvg = 0.5 * linC + 0.125 * (toLinear(l) + toLinear(r) + toLinear(u) + toLinear(d));
    vec3 col = toSRGB(mix(linC, linAvg, checker * 0.90));

    // Halo Trinitron très subtil sur hautes lumières uniquement + micro-contraste
    float lum = luma(col);
    vec3 halo = max(0.25 * (l + r + u + d) - vec3(0.68), vec3(0.0)) * 0.18;
    col = clamp(col * (1.03 - 0.03 * lum) + halo, 0.0, 1.0);
    FragColor = vec4(col, 1.0);
}

#endif
