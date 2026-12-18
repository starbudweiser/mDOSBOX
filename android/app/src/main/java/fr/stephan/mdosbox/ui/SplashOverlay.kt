package fr.stephan.mdosbox.ui

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import fr.stephan.mdosbox.R
import kotlin.math.pow

/**
 * Écran de démarrage : le logo mDOSBOX se pose lettre par lettre, un reflet passe sur la pierre, puis tout s'efface.
 * Même chronologie que sur Mac (SplashView.swift). Un toucher le ferme.
 */
@Composable
fun SplashOverlay(onFinish: () -> Unit) {
    val time = remember { Animatable(0f) }
    LaunchedEffect(Unit) {
        time.animateTo(TOTAL, tween((TOTAL * 1000).toInt(), easing = LinearEasing))
        onFinish()
    }
    val t = time.value
    val fade = if (t < 4.0f) (t / 0.2f).coerceIn(0f, 1f) else (1f - (t - 4.0f) / 0.5f).coerceIn(0f, 1f)

    // Fond transparent : seul le logo flotte au-dessus de l'appli.
    Box(
        Modifier
            .fillMaxSize()
            .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null) { onFinish() },
        contentAlignment = Alignment.Center
    ) {
        Box(Modifier.alpha(fade)) { Logo(t) }
    }
}

private const val TOTAL = 4.6f
private const val FULL_W = 603f
private const val FULL_H = 462f
private val LOGO_WIDTH = 190.dp

// x, y, largeur, hauteur de chaque lettre dans le logo complet (dev/tools/logo/layout.json).
private val LETTERS = listOf(
    floatArrayOf(27f, 4f, 554f, 387f),
    floatArrayOf(4f, 271f, 132f, 187f),
    floatArrayOf(105f, 263f, 125f, 192f),
    floatArrayOf(195f, 264f, 127f, 191f),
    floatArrayOf(289f, 270f, 125f, 188f),
    floatArrayOf(384f, 267f, 126f, 191f),
    floatArrayOf(471f, 259f, 128f, 191f),
    floatArrayOf(423f, 216f, 156f, 175f)
)
// Rang d'arrivée de chaque couche (le « m », derrière, arrive en dernier).
private val DELAYS = intArrayOf(5, 0, 1, 2, 3, 4, 5, 5)
private val DRAWABLES = listOf(
    R.drawable.mdosbox_logo_0, R.drawable.mdosbox_logo_1, R.drawable.mdosbox_logo_2, R.drawable.mdosbox_logo_3, R.drawable.mdosbox_logo_4, R.drawable.mdosbox_logo_5, R.drawable.mdosbox_logo_6, R.drawable.mdosbox_logo_7
)

private fun easeOutBack(p: Float): Float {
    val c1 = 1.25f
    val c3 = c1 + 1f
    return 1f + c3 * (p - 1f).pow(3) + c1 * (p - 1f).pow(2)
}

@Composable
private fun Logo(t: Float) {
    val height = LOGO_WIDTH * (FULL_H / FULL_W)
    // Un conteneur de la taille du logo ; chaque lettre est placée à sa position d'origine.
    Layout(
        content = {
            LETTERS.forEachIndexed { i, l ->
                val p = ((t - (0.15f + 0.11f * DELAYS[i])) / 0.5f).coerceIn(0f, 1f)
                val eased = easeOutBack(p)
                Image(
                    painter = painterResource(DRAWABLES[i]),
                    contentDescription = null,
                    contentScale = ContentScale.FillBounds,
                    modifier = Modifier
                        .graphicsLayer {
                            translationY = -56f * (1f - eased) * density
                            alpha = (p * 4f).coerceAtMost(1f)
                        }
                        .scale(0.88f + 0.12f * eased)
                )
            }
            // Reflet : une bande claire qui traverse les lettres, une seule fois.
            val s = ((t - 1.25f) / 0.8f).coerceIn(0f, 1f)
            if (s > 0f && s < 1f) {
                val center = -0.2f + s * 1.4f
                Image(
                    painter = painterResource(R.drawable.mdosbox_logo),
                    contentDescription = null,
                    contentScale = ContentScale.FillBounds,
                    modifier = Modifier
                        .graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
                        .drawWithContent {
                            drawContent()
                            drawRect(
                                brush = Brush.linearGradient(
                                    0f to Color.Transparent,
                                    (center - 0.14f).coerceIn(0f, 1f) to Color.Transparent,
                                    center.coerceIn(0f, 1f) to Color.White.copy(alpha = 0.55f),
                                    (center + 0.14f).coerceIn(0f, 1f) to Color.Transparent,
                                    1f to Color.Transparent,
                                    start = Offset.Zero, end = Offset(size.width, size.height)
                                ),
                                blendMode = BlendMode.SrcAtop
                            )
                        }
                )
            }
        },
        modifier = Modifier
    ) { measurables, constraints ->
        val w = LOGO_WIDTH.roundToPx()
        val h = height.roundToPx()
        val scale = w / FULL_W
        val placeables = measurables.mapIndexed { i, m ->
            if (i < LETTERS.size) {
                val l = LETTERS[i]
                // Bords arrondis à part : les couches qui se recouvrent restent alignées au pixel près.
                val x0 = Math.round(l[0] * scale); val x1 = Math.round((l[0] + l[2]) * scale)
                val y0 = Math.round(l[1] * scale); val y1 = Math.round((l[1] + l[3]) * scale)
                m.measure(androidx.compose.ui.unit.Constraints.fixed(x1 - x0, y1 - y0))
            } else m.measure(androidx.compose.ui.unit.Constraints.fixed(w, h))
        }
        layout(w, h) {
            placeables.forEachIndexed { i, pl ->
                if (i < LETTERS.size) pl.place(Math.round(LETTERS[i][0] * scale), Math.round(LETTERS[i][1] * scale))
                else pl.place(0, 0)
            }
        }
    }
}
