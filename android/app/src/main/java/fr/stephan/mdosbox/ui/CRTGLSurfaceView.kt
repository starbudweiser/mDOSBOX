package fr.stephan.mdosbox.ui

import android.content.Context
import android.opengl.GLES30
import android.opengl.GLSurfaceView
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
 * Vue OpenGL ES 3.0 affichant la vidéo DOSBox Pure avec shader CRT Adaptatif / Sharp,
 * et gestion native du stylet EMR Huion PW510 (ACTION_HOVER_MOVE + bouton latéral = clic droit).
 */
class CRTGLSurfaceView(
    context: Context,
    var shaderMode: ShaderMode = ShaderMode.CRT_AUTO,
    var aspect43: Boolean = true,
    var inputMode: InputControlMode = InputControlMode.STYLUS_DIRECT,
    var stylusHoverEnabled: Boolean = true,
    var stylusButtonRightClick: Boolean = true
) : GLSurfaceView(context) {

    private val renderer = CRTRenderer()
    private var lastTouchX = 0f
    private var lastTouchY = 0f

    init {
        setEGLContextClientVersion(3)
        setRenderer(renderer)
        renderMode = RENDERMODE_CONTINUOUSLY
    }

    override fun onHoverEvent(event: MotionEvent): Boolean {
        if (!stylusHoverEnabled) return super.onHoverEvent(event)
        val isStylus = event.getToolType(0) == MotionEvent.TOOL_TYPE_STYLUS
        if (!isStylus && inputMode != InputControlMode.STYLUS_DIRECT) return super.onHoverEvent(event)

        val (nx, ny) = toViewportNormalized(event.x, event.y)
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

            GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, textureId)
            val filter = if (shaderMode == ShaderMode.SHARP) GLES30.GL_NEAREST else GLES30.GL_LINEAR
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

            // Calcul viewport 4:3 centré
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
            val locCrt = GLES30.glGetUniformLocation(program, "uCrt")
            val locTexH = GLES30.glGetUniformLocation(program, "uTexHeight")

            GLES30.glActiveTexture(GLES30.GL_TEXTURE0)
            GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, textureId)
            GLES30.glUniform1i(locTex, 0)
            GLES30.glUniform1f(locCrt, if (shaderMode == ShaderMode.CRT_AUTO) 1f else 0f)
            GLES30.glUniform1f(locTexH, texH.toFloat())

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

        private val FRAGMENT_SHADER = """
            #version 300 es
            precision mediump float;
            in vec2 vUv;
            uniform sampler2D uTex;
            uniform float uCrt;
            uniform float uTexHeight;
            out vec4 fragColor;
            void main() {
                vec3 col = texture(uTex, vUv).rgb;
                if (uCrt > 0.5) {
                    float scan = sin(vUv.y * uTexHeight * 3.14159265) * 0.5 + 0.5;
                    float mask = mix(0.84, 1.04, scan);
                    col *= mask;
                }
                fragColor = vec4(col, 1.0);
            }
        """.trimIndent()
    }
}
