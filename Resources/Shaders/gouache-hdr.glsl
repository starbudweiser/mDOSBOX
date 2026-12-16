#version 330 core

/*

#pragma name        Main_Pass1
#pragma output_size Viewport

#pragma force_single_scan       on
#pragma force_no_pixel_doubling on

*/

// mDOSBOX — Gouache HDR (aplats fondus, courbes lissées, grain de papier)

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

// Fondu des effets avant la barre des verbes : pas de coupure visible en plein écran.
float sceneFade(float yTop) { return 1.0 - smoothstep(0.58, 0.72, yTop); }

vec3 texel(vec2 i) {
    return texture(INPUT_TEXTURE_0, (clamp(i, vec2(0.0), INPUT_SIZE_0 - 1.0) + 0.5) / INPUT_SIZE_0).rgb;
}

// Couleurs voisines (tramage, dégradés) fondues ; traits, texte et contours intacts.
vec3 flatTexel(vec2 i) {
    vec3 c = texel(i);
    vec3 sum = c;
    float total = 1.0;
    for (int y = -2; y <= 2; ++y) {
        for (int x = -2; x <= 2; ++x) {
            int d = abs(x) + abs(y);
            if (d == 0 || d > 2) continue;
            vec3 n = texel(i + vec2(float(x), float(y)));
            float w = smoothstep(0.24, 0.08, distance(n, c)) / float(d);
            sum += n * w;
            total += w;
        }
    }
    return sum / total;
}

bool sim(vec3 a, vec3 b) { return distance(a, b) < 0.22; }

// Agrandissement lissé : les escaliers deviennent des courbes, sans mélanger les aplats.
vec3 smoothUpscale(vec2 p, bool paint) {
    vec2 i = floor(p);
    vec2 f = p - i - 0.5;
    vec2 s = vec2(f.x < 0.0 ? -1.0 : 1.0, f.y < 0.0 ? -1.0 : 1.0);
    vec2 aa = max(fwidth(p), vec2(0.001));
    vec3 C = paint ? flatTexel(i) : texel(i);
    vec3 H = paint ? flatTexel(i + vec2(s.x, 0.0)) : texel(i + vec2(s.x, 0.0));
    vec3 V = paint ? flatTexel(i + vec2(0.0, s.y)) : texel(i + vec2(0.0, s.y));
    if (sim(H, V) && !sim(C, H)
        && !sim(H, texel(i - vec2(0.0, s.y))) && !sim(V, texel(i - vec2(s.x, 0.0)))) {
        float d = abs(f.x) + abs(f.y);
        float e = 0.7 * (aa.x + aa.y);
        return mix(C, 0.5 * (H + V), smoothstep(0.5 - e, 0.5 + e, d));
    }
    vec2 a = clamp((abs(f) - 0.5) / aa + 0.5, 0.0, 1.0);
    return mix(mix(C, H, a.x), V, a.y);
}

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

float noise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Trait de pinceau : bord légèrement irrégulier + grain de papier.
vec3 gouacheBase(vec2 uv, float yTop) {
    vec2 p = uv * INPUT_SIZE_0;
    vec2 wobble = vec2(noise(p * 0.38), noise(p * 0.38 + 17.0)) - 0.5;
    return smoothUpscale(p + wobble * 0.6 * sceneFade(yTop), true);
}

vec3 gouacheFinish(vec3 col, vec2 uv) {
    vec2 p = uv * INPUT_SIZE_0;
    float lum = luma(col);
    col = clamp(mix(vec3(lum), col, 1.14), 0.0, 1.0);
    float grain = noise(p * 2.6) * 0.65 + noise(vec2(p.x * 0.7, p.y * 3.5)) * 0.35 - 0.5;
    return clamp(col + grain * 0.11 * (1.0 - lum * 0.6) * smoothstep(0.03, 0.2, lum), 0.0, 1.0);
}

void main()
{
    vec3 col = gouacheFinish(gouacheBase(v_uv, 1.0 - v_uv.y), v_uv);
    FragColor = vec4(col, 1.0);
}

#endif
