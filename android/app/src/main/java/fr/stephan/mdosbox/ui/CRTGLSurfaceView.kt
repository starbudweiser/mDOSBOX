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
 *  - Restauration VGA 24-bit (De-Dither 2x2 + texte net + calibrage Dalle Mate Huion)
 *  - Gouache HDR (portable mSCUMM/mDOSBOX)
 *  - HD-2D Lumière Vivante (normales Sobel + bloom ACES + parallaxe stylet PW510)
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
        val isStylus = event.getToolType(0) == MotionEvent.TOOL_TYPE_STYLUS
        if (!isStylus && inputMode != InputControlMode.STYLUS_DIRECT) return super.onHoverEvent(event)

        val (nx, ny) = toViewportNormalized(event.x, event.y)
        pointerNormX = nx
        pointerNormY = ny
        when (event.actionMasked) {
            MotionEvent.ACTION_HOVER_ENTER,
            MotionEvent.ACTION_HOVER_MOVE -> {
                val rightBtn = stylusButtonRightClick && (event.buttonState and MotionEvent.BUTTON_STYLUS_PRIMARY) != 0
                EngineBridge.nativeSetPointer(nx, ny, false)
                EngineBridge.nativeSetMouse(0f, 0f, left = false, right = rightBtn, middle = false)
                return true
            }
        }
        return super.onHoverEvent(event)
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        val isStylus = event.getToolType(0) == MotionEvent.TOOL_TYPE_STYLUS
        val rightBtn = stylusButtonRightClick && (event.buttonState and MotionEvent.BUTTON_STYLUS_PRIMARY) != 0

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

            vec3 sampleGouache(vec2 uv) {
                vec2 px = 1.0 / max(uTexSize, vec2(1.0));
                vec3 orig = texture(uTex, clampUV(uv)).rgb;

                // Filtre Kuwahara 4 quadrants (rayon 2 px) -> véritables aplats peints à la gouache
                vec3 m[4];
                vec3 s[4];
                for (int k = 0; k < 4; ++k) {
                    m[k] = vec3(0.0);
                    s[k] = vec3(0.0);
                }

                for (int j = -2; j <= 0; ++j) {
                    for (int i = -2; i <= 0; ++i) {
                        vec3 c0 = texture(uTex, clampUV(uv + vec2(float(i), float(j)) * px)).rgb;
                        m[0] += c0; s[0] += c0 * c0;
                        vec3 c1 = texture(uTex, clampUV(uv + vec2(float(-i), float(j)) * px)).rgb;
                        m[1] += c1; s[1] += c1 * c1;
                        vec3 c2 = texture(uTex, clampUV(uv + vec2(float(i), float(-j)) * px)).rgb;
                        m[2] += c2; s[2] += c2 * c2;
                        vec3 c3 = texture(uTex, clampUV(uv + vec2(float(-i), float(-j)) * px)).rgb;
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

                // Contours encre subtils (Sobel) pour souligner les silhouettes peintes
                float lL = luma(texture(uTex, clampUV(uv + vec2(-px.x, 0.0))).rgb);
                float lR = luma(texture(uTex, clampUV(uv + vec2( px.x, 0.0))).rgb);
                float lU = luma(texture(uTex, clampUV(uv + vec2(0.0, -px.y))).rgb);
                float lD = luma(texture(uTex, clampUV(uv + vec2(0.0,  px.y))).rgb);
                float edge = clamp(length(vec2(lL - lR, lU - lD)) * 2.2, 0.0, 1.0);
                float ink = smoothstep(0.32, 0.85, edge) * 0.34;

                // Protection des micro-textes très contrastés
                float textSharp = smoothstep(0.65, 0.92, max(abs(luma(orig) - lL), abs(luma(orig) - lU)));
                vec3 painted = mix(kuwahara, orig, textSharp * 0.55);
                painted *= (1.0 - ink * (1.0 - textSharp * 0.7));

                // Vibrance gouache riche + papier chaud
                float lum = luma(painted);
                float maxC = max(painted.r, max(painted.g, painted.b));
                float minC = min(painted.r, min(painted.g, painted.b));
                float sat = (maxC - minC) / (maxC + 0.001);
                float vibrance = (1.0 - sat) * 0.42 + 0.14;
                painted = mix(vec3(lum), painted, 1.0 + vibrance);
                painted = pow(clamp(painted, 0.0, 1.0), vec3(0.94));
                painted *= vec3(1.02, 1.00, 0.96);

                vec2 gPos = uv * uTexSize * 1.15;
                float grain = fract(sin(dot(floor(gPos), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
                painted += grain * 0.018 * smoothstep(0.04, 0.25, lum);
                return clamp(painted, 0.0, 1.0);
            }

            vec3 applyHD2D(vec2 uv, bool useGouache) {
                vec2 px = 1.0 / max(uTexSize, vec2(1.0));
                float sceneMask = 1.0 - smoothstep(0.76, 0.86, uv.y);

                vec3 rawCenter = texture(uTex, clampUV(uv)).rgb;
                float lc = luma(rawCenter);
                float lx = abs(luma(texture(uTex, clampUV(uv + vec2(px.x * 2.0, 0.0))).rgb) - lc);
                float ly = abs(luma(texture(uTex, clampUV(uv + vec2(0.0, px.y * 2.0))).rgb) - lc);
                float detail = clamp((lx + ly) * 2.5, 0.0, 1.0);
                float depth = clamp(smoothstep(0.05, 0.75, uv.y) * 0.65 + detail * 0.30 + 0.05, 0.05, 0.98);

                vec2 ptrDelta = (clamp(uPointer, vec2(0.0), vec2(1.0)) - vec2(0.5)) * 2.0;
                vec2 pUV = clampUV(uv - ptrDelta * (depth - 0.45) * 0.0035 * sceneMask);

                vec3 col = useGouache ? sampleGouache(pUV) : texture(uTex, pUV).rgb;

                // Vrai Tilt-Shift / Bokeh Diorama (bande nette centrale, haut & bas floutés)
                float focusDist = abs(uv.y - 0.52);
                float tiltBlur = smoothstep(0.16, 0.48, focusDist) * sceneMask * 0.78;
                if (tiltBlur > 0.02) {
                    vec3 bokeh = vec3(0.0);
                    float rad = 2.6 * tiltBlur + 0.8;
                    for (int i = 0; i < 8; ++i) {
                        float a = float(i) * 0.78539816;
                        bokeh += texture(uTex, clampUV(pUV + vec2(cos(a), sin(a)) * px * rad)).rgb;
                    }
                    col = mix(col, bokeh / 8.0, tiltBlur);
                }

                // Normales Sobel pour éclairage relief 3D + Rim-Light chaud/froid
                float lL = luma(texture(uTex, clampUV(pUV + vec2(-px.x, 0.0))).rgb);
                float lR = luma(texture(uTex, clampUV(pUV + vec2( px.x, 0.0))).rgb);
                float lU = luma(texture(uTex, clampUV(pUV + vec2(0.0, -px.y))).rgb);
                float lD = luma(texture(uTex, clampUV(pUV + vec2(0.0,  px.y))).rgb);
                vec3 normal = normalize(vec3((lL - lR) * 2.8, (lU - lD) * 2.8, 0.52));

                // Bloom cinématique généreux sur 2 anneaux (halos de flammes, ciel, torches, HUD lumineux)
                vec3 bloomAccum = vec3(0.0);
                vec2 lightVec = vec2(0.0);
                vec3 lightCol = vec3(0.0);
                float lightWeight = 0.0;
                for (int i = 0; i < 8; ++i) {
                    float ang = float(i) * 0.78539816;
                    vec2 dir = vec2(cos(ang), sin(ang));
                    vec3 s1 = texture(uTex, clampUV(pUV + dir * px * 5.0)).rgb;
                    vec3 s2 = texture(uTex, clampUV(pUV + dir * px * 14.0)).rgb;
                    float em1 = smoothstep(0.42, 0.90, max(luma(s1), max(s1.r, s1.g) * 0.95));
                    float em2 = smoothstep(0.46, 0.92, max(luma(s2), max(s2.r, s2.g) * 0.95));
                    bloomAccum += s1 * em1 * 0.65 + s2 * em2 * 0.35;
                    float w = em1 * 0.7 + em2 * 0.3;
                    lightVec += dir * w;
                    lightCol += (s1 * em1 + s2 * em2 * 0.5);
                    lightWeight += w;
                }
                bloomAccum /= 8.0;

                float warmth = clamp((bloomAccum.r - bloomAccum.b) * 1.8, 0.0, 1.0);
                float flicker = 1.0 + warmth * (0.06 * sin(uTime * 6.3 + uv.x * 7.0)
                                              + 0.04 * sin(uTime * 13.7 + uv.y * 5.0));

                vec3 linCol = toLinear(col);
                if (lightWeight > 0.01) {
                    vec3 normLightDir = normalize(vec3(lightVec, 0.40 * lightWeight + 0.25));
                    float ndotl = max(dot(normal, normLightDir), 0.0);
                    vec3 avgLight = lightCol / max(lightWeight, 0.001);
                    linCol += linCol * avgLight * (0.45 + 1.15 * ndotl) * min(lightWeight * 0.34, 0.58) * sceneMask * flicker;
                }

                // Rim-light directionnel chaud (soleil/torche) + ombre bleutée froide
                float sunRim = max(dot(normal, normalize(vec3(0.6, -0.6, 0.45))), 0.0);
                linCol += linCol * vec3(1.18, 0.96, 0.74) * pow(sunRim, 2.0) * 0.26 * sceneMask;
                linCol += toLinear(bloomAccum) * (0.78 * flicker) * (0.45 + 0.55 * sceneMask);

                // Brume atmosphérique bleutée en haut de scène
                float atmo = smoothstep(0.32, 0.04, uv.y) * sceneMask * 0.16;
                linCol = mix(linCol, linCol * vec3(0.86, 0.94, 1.14) + vec3(0.015, 0.024, 0.045), atmo);

                // Tone-mapping ACES contrasté + vignette cinéma
                vec3 mapped = (linCol * (2.51 * linCol + 0.03)) / (linCol * (2.43 * linCol + 0.59) + 0.14);
                vec3 finalCol = mix(toSRGB(linCol), toSRGB(mapped), 0.72 * sceneMask);
                vec2 vPos = uv - vec2(0.5);
                finalCol *= clamp(1.0 - dot(vPos, vPos) * 0.38 * sceneMask, 0.72, 1.0);
                return clamp(finalCol, 0.0, 1.0);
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
                    col = sampleGouache(vUv);
                } else if (uMode < 4.5) {
                    col = applyHD2D(vUv, false);
                } else {
                    col = applyHD2D(vUv, true);
                }
                fragColor = vec4(col, 1.0);
            }
        """.trimIndent()
    }
}
