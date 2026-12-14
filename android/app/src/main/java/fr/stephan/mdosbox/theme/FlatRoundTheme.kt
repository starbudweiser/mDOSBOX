package fr.stephan.mdosbox.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import fr.stephan.mdosbox.core.AppThemeMode
import fr.stephan.mdosbox.core.PastelColor

data class FlatRoundPalette(
    val isDark: Boolean,
    val bg: Color,
    val main: Color,
    val panel: Color,
    val card: Color,
    val cardAlt: Color,
    val field: Color,
    val ctl: Color,
    val selected: Color,
    val border: Color,
    val borderSubtle: Color,
    val text: Color,
    val textMuted: Color,
    val brandM: Color,
    val accent: Color,
    val onAccent: Color,
    val accentText: Color,
    val ok: Color,
    val warn: Color,
    val danger: Color
)

private val DarkPalette = FlatRoundPalette(
    isDark = true,
    bg = Color(0xFF131316),
    main = Color(0xFF1C1C1F),
    panel = Color(0xFF232327),
    card = Color(0xFF232327),
    cardAlt = Color(0xFF1C1C1F),
    field = Color(0xFF2C2C31),
    ctl = Color(0xFF2C2C31),
    selected = Color(0xFF35353A),
    border = Color(0x17FFFFFF),
    borderSubtle = Color(0x12FFFFFF),
    text = Color(0xFFF5F5F7),
    textMuted = Color(0xFF98989F),
    brandM = Color(0xFFF59E0B),
    accent = Color(0xFF84C2FF),
    onAccent = Color(0xFF062847),
    accentText = Color(0xFF84C2FF),
    ok = Color(0xFF8EE6AD),
    warn = Color(0xFFF9CF87),
    danger = Color(0xFFF79D9D)
)

private val LightSandPalette = FlatRoundPalette(
    isDark = false,
    bg = Color(0xFFECE3D0),
    main = Color(0xFFF7F1E3),
    panel = Color(0xFFF7F1E3),
    card = Color(0xFFF7F1E3),
    cardAlt = Color(0xFFEFE7D3),
    field = Color(0xFFE6DCC4),
    ctl = Color(0xFFE1D6BD),
    selected = Color(0xFFDBCDAE),
    border = Color(0xFFD6C9AB),
    borderSubtle = Color(0xFFE3D9C1),
    text = Color(0xFF2B2619),
    textMuted = Color(0xFF5C533D),
    brandM = Color(0xFFC25E1A),
    accent = Color(0xFFE78A4E),
    onAccent = Color(0xFF1C180E),
    accentText = Color(0xFFA8501C),
    ok = Color(0xFF276038),
    warn = Color(0xFF764B06),
    danger = Color(0xFF9E2C1B)
)

val LocalFlatPalette = staticCompositionLocalOf { DarkPalette }

fun pastelPair(c: PastelColor): Pair<Color, Color> = when (c) {
    PastelColor.CORAL -> Color(0xFFF79D9D) to Color(0xFF4A1010)
    PastelColor.CYAN -> Color(0xFF7DD3E8) to Color(0xFF092C36)
    PastelColor.PEACH -> Color(0xFFF9CF87) to Color(0xFF422804)
    PastelColor.LAV -> Color(0xFFB8A9FF) to Color(0xFF20164D)
    PastelColor.LILAC -> Color(0xFFE2A8F8) to Color(0xFF381147)
    PastelColor.MINT -> Color(0xFF8EE6AD) to Color(0xFF0E331C)
}

@Composable
fun FlatRoundTheme(mode: AppThemeMode, content: @Composable () -> Unit) {
    val useDark = when (mode) {
        AppThemeMode.DARK -> true
        AppThemeMode.LIGHT -> false
        AppThemeMode.AUTO -> isSystemInDarkTheme()
    }
    val palette = if (useDark) DarkPalette else LightSandPalette
    val scheme = if (useDark) {
        darkColorScheme(
            primary = palette.accent,
            onPrimary = palette.onAccent,
            background = palette.bg,
            surface = palette.card,
            onBackground = palette.text,
            onSurface = palette.text
        )
    } else {
        lightColorScheme(
            primary = palette.accent,
            onPrimary = palette.onAccent,
            background = palette.bg,
            surface = palette.card,
            onBackground = palette.text,
            onSurface = palette.text
        )
    }
    CompositionLocalProvider(LocalFlatPalette provides palette) {
        MaterialTheme(colorScheme = scheme, content = content)
    }
}
