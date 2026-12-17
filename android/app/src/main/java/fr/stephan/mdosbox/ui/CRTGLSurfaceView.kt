package fr.stephan.mdosbox.ui

import android.content.Context
import android.graphics.Bitmap
import android.opengl.GLES30
import android.opengl.GLSurfaceView
import android.os.SystemClock
import android.util.Log
import android.view.MotionEvent
import fr.stephan.mdosbox.core.EngineBridge
import fr.stephan.mdosbox.core.InputControlMode
import fr.stephan.mdosbox.core.ShaderMode
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10

/**
 * Vue OpenGL ES 3.0 affichant la vidéo DOSBox Pure avec les modes :
 *  - CRT Adaptatif (scanlines subtiles)
 *  - Restauration VGA 24-bit (De-Dither 2x2 + texte net + calibrage dalle mate)
 *  - Gouache HDR (portable mSCUMM/mDOSBOX)
 *  - HD-2D Lumière Vivante (courbes lissées + halos + ambiance + profondeur)
 *  - Gouache + HD-2D (combiné)
 *  - Sharp / Brut
 */
class CRTGLSurfaceView(
    context: Context,
    @Volatile var shaderMode: ShaderMode = ShaderMode.CRT_AUTO,
    @Volatile var aspect43: Boolean = true,
    @Volatile var inputMode: InputControlMode = InputControlMode.STYLUS_DIRECT,
    @Volatile var stylusHoverEnabled: Boolean = true,
    @Volatile var stylusButtonRightClick: Boolean = true
) : GLSurfaceView(context) {

    private val renderer = CRTRenderer()
    private var lastTouchX = 0f
    private var lastTouchY = 0f
    @Volatile private var pointerNormX = 0.5f
    @Volatile private var pointerNormY = 0.5f

    init {
        setEGLContextClientVersion(3)
        setRenderer(renderer)
        renderMode = RENDERMODE_CONTINUOUSLY
    }

    /** Capture instantanée du framebuffer natif DOS en Bitmap ARGB_8888 (Carnet, Time Machine, Loupe). */
    fun captureFrameBitmap(): Bitmap? {
        val info = EngineBridge.nativeCopyVideoInfo()
        val w = info[0]
        val h = info[1]
        if (w <= 0 || h <= 0) return null
        val buf = ByteBuffer.allocateDirect(w * h * 4)
        if (!EngineBridge.nativeCopyVideoFrame(buf)) return null
        buf.position(0)
        return try {
            val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            bmp.copyPixelsFromBuffer(buf)
            bmp
        } catch (_: Exception) {
            null
        }
    }

    override fun onHoverEvent(event: MotionEvent): Boolean {
        if (!stylusHoverEnabled) return super.onHoverEvent(event)
        val isStylus = isStylusTool(event)
        if (!isStylus && inputMode != InputControlMode.STYLUS_DIRECT) return super.onHoverEvent(event)

        val (nx, ny) = toViewportNormalized(event.x, event.y)
        pointerNormX = nx
        pointerNormY = ny
        when (event.actionMasked) {
            MotionEvent.ACTION_HOVER_ENTER,
            MotionEvent.ACTION_HOVER_MOVE -> {
                val rightBtn = isRightClick(event)
                EngineBridge.nativeSetPointer(nx, ny, false)
                EngineBridge.nativeSetMouse(0f, 0f, left = false, right = rightBtn, middle = false)
                return true
            }
        }
        return super.onHoverEvent(event)
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        val isStylus = isStylusTool(event)
        val rightBtn = isRightClick(event)

        if (isStylus || inputMode == InputControlMode.STYLUS_DIRECT) {
            val (nx, ny) = toViewportNormalized(event.x, event.y)
            pointerNormX = nx
            pointerNormY = ny
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN, MotionEvent.ACTION_MOVE -> {
                    EngineBridge.nativeSetPointer(nx, ny, !rightBtn)
                    EngineBridge.nativeSetMouse(0f, 0f, left = !rightBtn, right = rightBtn, middle = false)
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    EngineBridge.nativeSetPointer(nx, ny, false)
                    EngineBridge.nativeSetMouse(0f, 0f, left = false, right = false, middle = false)
                }
            }
            return true
        }

        // Mode trackpad tactile relatif
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                lastTouchX = event.x
                lastTouchY = event.y
                EngineBridge.nativeSetMouse(0f, 0f, left = event.pointerCount == 1, right = event.pointerCount >= 2, middle = false)
            }
            MotionEvent.ACTION_MOVE -> {
                val dx = (event.x - lastTouchX) * 1.1f
                val dy = (event.y - lastTouchY) * 1.1f
                lastTouchX = event.x
                lastTouchY = event.y
                EngineBridge.nativeSetMouse(dx, dy, left = event.pointerCount == 1, right = event.pointerCount >= 2, middle = false)
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                EngineBridge.nativeSetMouse(0f, 0f, left = false, right = false, middle = false)
            }
        }
        return true
    }

    /** Pointe du stylet ou gomme (les stylets sans bouton latéral ont une gomme à l'autre bout). */
    private fun isStylusTool(e: MotionEvent): Boolean {
        val t = e.getToolType(0)
        return t == MotionEvent.TOOL_TYPE_STYLUS || t == MotionEvent.TOOL_TYPE_ERASER
    }

    /** Clic droit : bouton du stylet s'il existe, sinon la gomme. */
    private fun isRightClick(e: MotionEvent): Boolean =
        stylusButtonRightClick && (
            e.getToolType(0) == MotionEvent.TOOL_TYPE_ERASER ||
            (e.buttonState and MotionEvent.BUTTON_STYLUS_PRIMARY) != 0
        )

    private fun toViewportNormalized(x: Float, y: Float): Pair<Float, Float> {
        val vp = renderer.viewportRect
        val nx = ((x - vp[0]) / vp[2].coerceAtLeast(1f)).coerceIn(0f, 1f)
        val ny = ((y - vp[1]) / vp[3].coerceAtLeast(1f)).coerceIn(0f, 1f)
        return nx to ny
    }

    private inner class CRTRenderer : Renderer {
        var viewportRect = floatArrayOf(0f, 0f, 1f, 1f)
        private var program = 0
        private var textureId = 0
        private var surfaceW = 1
        private var surfaceH = 1
        private var texW = 0
        private var texH = 0
        private var lastFrame = -1
        private val startMs = SystemClock.uptimeMillis()
        private var pixelBuffer: ByteBuffer = ByteBuffer.allocateDirect(1024 * 768 * 4)

        private val quadBuffer: FloatBuffer = ByteBuffer.allocateDirect(16 * 4)
            .order(ByteOrder.nativeOrder())
            .asFloatBuffer()
            .apply {
                put(
                    floatArrayOf(
                        -1f, -1f, 0f, 1f,
                        1f, -1f, 1f, 1f,
                        -1f, 1f, 0f, 0f,
                        1f, 1f, 1f, 0f
                    )
                )
                position(0)
            }

        override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
            GLES30.glClearColor(0.035f, 0.035f, 0.043f, 1f)
            val vs = compileShader(GLES30.GL_VERTEX_SHADER, VERTEX_SHADER)
            val fs = compileShader(GLES30.GL_FRAGMENT_SHADER, FRAGMENT_SHADER)
            program = GLES30.glCreateProgram()
            GLES30.glAttachShader(program, vs)
            GLES30.glAttachShader(program, fs)
            GLES30.glLinkProgram(program)
            val linkStatus = IntArray(1)
            GLES30.glGetProgramiv(program, GLES30.GL_LINK_STATUS, linkStatus, 0)
            if (linkStatus[0] == 0) {
                Log.e("mDOSBOX", "GL link error: ${GLES30.glGetProgramInfoLog(program)}")
            }

            val tex = IntArray(1)
            GLES30.glGenTextures(1, tex, 0)
            textureId = tex[0]
            GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, textureId)
            GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_WRAP_S, GLES30.GL_CLAMP_TO_EDGE)
            GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_WRAP_T, GLES30.GL_CLAMP_TO_EDGE)
        }

        override fun onSurfaceChanged(gl: GL10?, width: Int, height: Int) {
            surfaceW = width.coerceAtLeast(1)
            surfaceH = height.coerceAtLeast(1)
        }

        override fun onDrawFrame(gl: GL10?) {
            val info = EngineBridge.nativeCopyVideoInfo()
            val w = info[0].coerceAtLeast(1)
            val h = info[1].coerceAtLeast(1)
            val frame = info[2]

            val needed = w * h * 4
            if (pixelBuffer.capacity() < needed) {
                pixelBuffer = ByteBuffer.allocateDirect(needed)
            }

            val mode = shaderMode
            GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, textureId)
            val filter = when (mode) {
                ShaderMode.SHARP, ShaderMode.NONE, ShaderMode.VGA_RESTORE -> GLES30.GL_NEAREST
                else -> GLES30.GL_LINEAR
            }
            GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MIN_FILTER, filter)
            GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MAG_FILTER, filter)

            if (frame != lastFrame && EngineBridge.nativeCopyVideoFrame(pixelBuffer)) {
                pixelBuffer.position(0)
                if (w != texW || h != texH) {
                    GLES30.glTexImage2D(GLES30.GL_TEXTURE_2D, 0, GLES30.GL_RGBA, w, h, 0, GLES30.GL_RGBA, GLES30.GL_UNSIGNED_BYTE, pixelBuffer)
                    texW = w
                    texH = h
                } else {
                    GLES30.glTexSubImage2D(GLES30.GL_TEXTURE_2D, 0, 0, 0, w, h, GLES30.GL_RGBA, GLES30.GL_UNSIGNED_BYTE, pixelBuffer)
                }
                lastFrame = frame
            }

            val targetAspect = if (aspect43) 4f / 3f else surfaceW.toFloat() / surfaceH.toFloat()
            val viewAspect = surfaceW.toFloat() / surfaceH.toFloat()
            val vpW: Int
            val vpH: Int
            if (viewAspect > targetAspect) {
                vpH = surfaceH
                vpW = (surfaceH * targetAspect).toInt()
            } else {
                vpW = surfaceW
                vpH = (surfaceW / targetAspect).toInt()
            }
            val vpX = (surfaceW - vpW) / 2
            val vpY = (surfaceH - vpH) / 2
            viewportRect = floatArrayOf(vpX.toFloat(), vpY.toFloat(), vpW.toFloat(), vpH.toFloat())

            GLES30.glViewport(0, 0, surfaceW, surfaceH)
            GLES30.glClear(GLES30.GL_COLOR_BUFFER_BIT)
            if (texW == 0) return

            GLES30.glViewport(vpX, vpY, vpW, vpH)
            GLES30.glUseProgram(program)

            val locPos = GLES30.glGetAttribLocation(program, "aPos")
            val locUv = GLES30.glGetAttribLocation(program, "aUv")
            val locTex = GLES30.glGetUniformLocation(program, "uTex")
            val locMode = GLES30.glGetUniformLocation(program, "uMode")
            val locTexSize = GLES30.glGetUniformLocation(program, "uTexSize")
            val locTime = GLES30.glGetUniformLocation(program, "uTime")
            val locPtr = GLES30.glGetUniformLocation(program, "uPointer")

            val modeId = when (mode) {
                ShaderMode.SHARP, ShaderMode.NONE -> 0f
                ShaderMode.CRT_AUTO -> 1f
                ShaderMode.VGA_RESTORE -> 2f
                ShaderMode.GOUACHE_HDR -> 3f
                ShaderMode.HD2D_LIVING -> 4f
                ShaderMode.GOUACHE_HD2D -> 5f
            }

            GLES30.glActiveTexture(GLES30.GL_TEXTURE0)
            GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, textureId)
            GLES30.glUniform1i(locTex, 0)
            GLES30.glUniform1f(locMode, modeId)
            GLES30.glUniform2f(locTexSize, texW.toFloat(), texH.toFloat())
            GLES30.glUniform1f(locTime, (SystemClock.uptimeMillis() - startMs) / 1000f)
            GLES30.glUniform2f(locPtr, pointerNormX, pointerNormY)

            quadBuffer.position(0)
            GLES30.glEnableVertexAttribArray(locPos)
            GLES30.glVertexAttribPointer(locPos, 2, GLES30.GL_FLOAT, false, 16, quadBuffer)
            quadBuffer.position(2)
            GLES30.glEnableVertexAttribArray(locUv)
            GLES30.glVertexAttribPointer(locUv, 2, GLES30.GL_FLOAT, false, 16, quadBuffer)

            GLES30.glDrawArrays(GLES30.GL_TRIANGLE_STRIP, 0, 4)
            GLES30.glDisableVertexAttribArray(locPos)
            GLES30.glDisableVertexAttribArray(locUv)
        }

        private fun compileShader(type: Int, src: String): Int {
            val s = GLES30.glCreateShader(type)
            GLES30.glShaderSource(s, src)
            GLES30.glCompileShader(s)
            val status = IntArray(1)
            GLES30.glGetShaderiv(s, GLES30.GL_COMPILE_STATUS, status, 0)
            if (status[0] == 0) {
                Log.e("mDOSBOX", "GL shader error ($type): ${GLES30.glGetShaderInfoLog(s)}")
            }
            return s
        }
    }

    companion object {
        private val VERTEX_SHADER = """
            #version 300 es
            in vec2 aPos;
            in vec2 aUv;
            out vec2 vUv;
            void main() {
                vUv = aUv;
                gl_Position = vec4(aPos, 0.0, 1.0);
            }
        """.trimIndent()

        // Pipeline unifié mDOSBOX + mSCUMM (CRT, VGA Restore Dalle Mate, Gouache HDR, HD-2D Lumière Vivante)
        private val FRAGMENT_SHADER = """
            #version 300 es
            precision highp float;
            in vec2 vUv;
            uniform sampler2D uTex;
            uniform float uMode;
            uniform vec2 uTexSize;
            uniform float uTime;
            uniform vec2 uPointer;
            out vec4 fragColor;

            float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

            // Fondu des effets avant la barre des verbes : pas de coupure visible en plein écran.
            float sceneFade(float yTop) { return 1.0 - smoothstep(0.58, 0.72, yTop); }
            vec3 toLinear(vec3 c) { return pow(max(c, vec3(0.0)), vec3(2.2)); }
            vec3 toSRGB(vec3 c) { return pow(max(c, vec3(0.0)), vec3(1.0 / 2.2)); }
            vec2 clampUV(vec2 uv) {
                vec2 halfPx = 0.5 / max(uTexSize, vec2(1.0));
                return clamp(uv, halfPx, vec2(1.0) - halfPx);
            }

            vec3 sampleVgaRestore(vec2 uv) {
                vec2 px = 1.0 / max(uTexSize, vec2(1.0));
                vec3 c = texture(uTex, clampUV(uv)).rgb;
                vec3 l = texture(uTex, clampUV(uv + vec2(-px.x, 0.0))).rgb;
                vec3 r = texture(uTex, clampUV(uv + vec2( px.x, 0.0))).rgb;
                vec3 u = texture(uTex, clampUV(uv + vec2(0.0, -px.y))).rgb;
                vec3 d = texture(uTex, clampUV(uv + vec2(0.0,  px.y))).rgb;

                float pairLR = length(l - r);
                float pairUD = length(u - d);
                float diffC  = length(c - 0.5 * (l + r)) + length(c - 0.5 * (u + d));
                float textLock = smoothstep(0.62, 0.25, max(abs(luma(c) - luma(l)), abs(luma(c) - luma(u))));
                float checker = smoothstep(0.20, 0.02, pairLR)
                              * smoothstep(0.20, 0.02, pairUD)
                              * smoothstep(0.03, 0.14, diffC)
                              * textLock;

                vec3 linC = toLinear(c);
                vec3 linAvg = 0.5 * linC + 0.125 * (toLinear(l) + toLinear(r) + toLinear(u) + toLinear(d));
                vec3 col = toSRGB(mix(linC, linAvg, checker * 0.92));

                // Rehaussement de netteté micro-contraste (unsharp mask léger) + Trinitron
                vec3 blur = 0.25 * (l + r + u + d);
                col = clamp(col + (col - blur) * 0.28 * textLock, 0.0, 1.0);
                float lum = luma(col);
                col = mix(vec3(lum), col, 1.18);
                col = pow(clamp(col, 0.0, 1.0), vec3(0.93));
                return clamp(col, 0.0, 1.0);
            }

            vec3 texel(vec2 i) {
                return texture(uTex, (clamp(i, vec2(0.0), uTexSize - 1.0) + 0.5) / uTexSize).rgb;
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
                vec2 p = uv * uTexSize;
                vec2 wobble = vec2(noise(p * 0.38), noise(p * 0.38 + 17.0)) - 0.5;
                return smoothUpscale(p + wobble * 0.6 * sceneFade(yTop), true);
            }

            vec3 gouacheFinish(vec3 col, vec2 uv) {
                vec2 p = uv * uTexSize;
                float lum = luma(col);
                col = clamp(mix(vec3(lum), col, 1.14), 0.0, 1.0);
                float grain = noise(p * 2.6) * 0.65 + noise(vec2(p.x * 0.7, p.y * 3.5)) * 0.35 - 0.5;
                return clamp(col + grain * 0.11 * (1.0 - lum * 0.6) * smoothstep(0.03, 0.2, lum), 0.0, 1.0);
            }

            vec3 softTexel(vec2 p) {
                vec2 q = p - 0.5;
                vec2 i = floor(q);
                vec2 f = q - i;
                return mix(mix(texel(i), texel(i + vec2(1.0, 0.0)), f.x),
                           mix(texel(i + vec2(0.0, 1.0)), texel(i + vec2(1.0, 1.0)), f.x), f.y);
            }

            // yTop : 0 en haut de l'écran, 1 en bas. La barre des verbes (y >= 0.72) n'est pas retouchée ; fondu à partir de 0.58.
            vec3 hd2dLight(vec3 col, vec2 uv, float yTop, float flicker) {
                float fade = sceneFade(yTop);
                if (fade <= 0.0) return col;
                vec3 base = col;
                vec2 p = uv * uTexSize;
                vec3 glow = vec3(0.0);
                vec3 haze = vec3(0.0);
                float total = 0.0;
                for (int i = 0; i < 32; ++i) {
                    float r = 1.0 + 8.0 * sqrt((float(i) + 0.5) / 32.0);
                    float a = float(i) * 2.399963;
                    vec3 s = softTexel(p + vec2(cos(a), sin(a)) * r);
                    float w = exp(-r * r / 34.0);
                    glow += s * smoothstep(0.55, 0.92, luma(s)) * w;
                    haze += s * w;
                    total += w;
                }
                glow /= total;
                haze /= total;

                // Halo des sources claires (mode « écran » : jamais de blanc brûlé)
                col += (1.0 - col) * glow * vec3(0.55, 0.47, 0.34) * flicker;
                // Lumière ambiante colorée qui déborde sur les zones sombres voisines
                col += haze * (1.0 - col) * (1.0 - luma(col)) * 0.22;
                // Contraste doux, ombres froides et lumières chaudes
                col = mix(col, col * col * (3.0 - 2.0 * col), 0.30);
                col *= mix(vec3(0.90, 0.95, 1.10), vec3(1.05, 1.01, 0.95), smoothstep(0.15, 0.75, luma(col)));
                // Profondeur : vignette sur la seule zone de jeu
                vec2 v = vec2(uv.x - 0.5, (yTop - 0.36) * 1.35);
                col *= 1.0 - 0.45 * smoothstep(0.12, 0.45, dot(v, v));
                return mix(base, clamp(col, 0.0, 1.0), fade);
            }

            void main() {
                vec3 col;
                if (uMode < 0.5) {
                    col = texture(uTex, vUv).rgb;
                } else if (uMode < 1.5) {
                    col = texture(uTex, vUv).rgb;
                    float scan = sin(vUv.y * uTexSize.y * 3.14159265) * 0.5 + 0.5;
                    col *= mix(0.84, 1.04, scan);
                } else if (uMode < 2.5) {
                    col = sampleVgaRestore(vUv);
                } else if (uMode < 3.5) {
                    col = gouacheFinish(gouacheBase(vUv, vUv.y), vUv);
                } else if (uMode < 4.5) {
                    float flicker = 1.0 + 0.05 * sin(uTime * 6.3) + 0.03 * sin(uTime * 13.7);
                    col = hd2dLight(smoothUpscale(vUv * uTexSize, false), vUv, vUv.y, flicker);
                } else {
                    float flicker = 1.0 + 0.05 * sin(uTime * 6.3) + 0.03 * sin(uTime * 13.7);
                    col = gouacheFinish(hd2dLight(gouacheBase(vUv, vUv.y), vUv, vUv.y, flicker), vUv);
                }
                fragColor = vec4(col, 1.0);
            }
        """.trimIndent()
    }
}
