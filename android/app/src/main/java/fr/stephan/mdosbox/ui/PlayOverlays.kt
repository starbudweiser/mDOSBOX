package fr.stephan.mdosbox.ui

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas as AndroidCanvas
import android.graphics.Paint as AndroidPaint
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import fr.stephan.mdosbox.core.AudioLibraryManager
import fr.stephan.mdosbox.core.LibraryRepository
import fr.stephan.mdosbox.core.Localization
import fr.stephan.mdosbox.core.TimeMachineEntry
import java.io.File
import java.io.FileOutputStream

data class InkStroke(
    val points: List<Offset>,
    val color: Color,
    val widthPx: Float,
    val eraser: Boolean = false
)

/**
 * Carnet d'Enquête manuscrit au Stylet PW510 (mode Grille ou Annotation sur capture figée).
 * Sauvegardé en PNG par jeu dans notes/<gameId>_note.png.
 */
@Composable
fun InvestigationNotebookOverlay(
    noteFile: File,
    gameFrame: Bitmap?,
    onClose: () -> Unit
) {
    val paletteColors = listOf(
        Color(0xFFF4F4F7),
        Color(0xFF84C2FF),
        Color(0xFFF9CF87),
        Color(0xFFF79D9D),
        Color(0xFF8EE6AD)
    )
    var selectedColor by remember { mutableStateOf(paletteColors[1]) }
    var eraserMode by remember { mutableStateOf(false) }
    var useGameBackground by remember { mutableStateOf(gameFrame != null) }
    var strokes by remember { mutableStateOf<List<InkStroke>>(emptyList()) }
    var activePoints by remember { mutableStateOf<List<Offset>>(emptyList()) }
    var canvasSize by remember { mutableStateOf(IntSize(1, 1)) }
    var savedBanner by remember { mutableStateOf(false) }

    val existingNoteBmp = remember(noteFile.absolutePath) {
        if (noteFile.exists()) BitmapFactory.decodeFile(noteFile.absolutePath) else null
    }
    var baseBitmap by remember { mutableStateOf(existingNoteBmp) }

    fun saveNotebookPng() {
        val w = canvasSize.width.coerceAtLeast(640)
        val h = canvasSize.height.coerceAtLeast(400)
        val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val c = AndroidCanvas(out)
        c.drawColor(0xFF14151A.toInt())
        if (useGameBackground && gameFrame != null) {
            val scaled = Bitmap.createScaledBitmap(gameFrame, w, h, false)
            val pBg = AndroidPaint().apply { alpha = 155 }
            c.drawBitmap(scaled, 0f, 0f, pBg)
        }
        baseBitmap?.let {
            val scaled = Bitmap.createScaledBitmap(it, w, h, true)
            c.drawBitmap(scaled, 0f, 0f, null)
        }
        val paint = AndroidPaint().apply {
            style = AndroidPaint.Style.STROKE
            strokeCap = AndroidPaint.Cap.ROUND
            strokeJoin = AndroidPaint.Join.ROUND
            isAntiAlias = true
        }
        for (s in strokes) {
            if (s.points.size < 2) continue
            paint.color = if (s.eraser) 0xFF14151A.toInt() else s.color.toArgb()
            paint.strokeWidth = s.widthPx
            val p = android.graphics.Path()
            p.moveTo(s.points[0].x, s.points[0].y)
            for (i in 1 until s.points.size) p.lineTo(s.points[i].x, s.points[i].y)
            c.drawPath(p, paint)
        }
        noteFile.parentFile?.mkdirs()
        FileOutputStream(noteFile).use { outStream ->
            out.compress(Bitmap.CompressFormat.PNG, 92, outStream)
        }
        baseBitmap = out
        strokes = emptyList()
        savedBanner = true
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color(0xEB0E0F12))
            .padding(14.dp)
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .clip(RoundedCornerShape(14.dp))
                .background(Color(0xFF17181D))
                .border(0.5.dp, Color(0x26FFFFFF), RoundedCornerShape(14.dp))
                .padding(10.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    Localization.androidString("and.notebook.title"),
                    color = Color(0xFFF3F3F5),
                    fontSize = 14.sp,
                    fontWeight = FontWeight.Bold
                )
                Spacer(Modifier.weight(1f))
                for (col in paletteColors) {
                    val active = !eraserMode && selectedColor == col
                    Box(
                        modifier = Modifier
                            .size(26.dp)
                            .clip(CircleShape)
                            .background(col)
                            .then(if (active) Modifier.border(2.5.dp, Color.White, CircleShape) else Modifier)
                            .clickable {
                                selectedColor = col
                                eraserMode = false
                            }
                    )
                }
                OverlayChip(
                    text = Localization.androidString("and.notebook.eraser"),
                    active = eraserMode
                ) { eraserMode = !eraserMode }
                OverlayChip(
                    text = if (useGameBackground) Localization.androidString("and.notebook.bgGame") else Localization.androidString("and.notebook.bgGrid"),
                    active = useGameBackground
                ) { useGameBackground = !useGameBackground }
                OverlayChip(text = Localization.androidString("and.notebook.undo"), active = false) {
                    if (strokes.isNotEmpty()) strokes = strokes.dropLast(1)
                }
                OverlayChip(text = Localization.androidString("and.notebook.clear"), active = false) {
                    strokes = emptyList()
                    baseBitmap = null
                    noteFile.delete()
                }
                OverlayChip(
                    text = if (savedBanner) "✓" else Localization.androidString("and.notebook.save"),
                    active = true
                ) { saveNotebookPng() }
                OverlayChip(text = "✕", active = false) {
                    if (strokes.isNotEmpty()) saveNotebookPng()
                    onClose()
                }
            }

            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .background(Color(0xFF14151A))
                    .onSizeChanged { canvasSize = it }
            ) {
                if (useGameBackground && gameFrame != null) {
                    Image(
                        bitmap = gameFrame.asImageBitmap(),
                        contentDescription = null,
                        contentScale = ContentScale.Fit,
                        filterQuality = FilterQuality.None,
                        alpha = 0.55f,
                        modifier = Modifier.fillMaxSize()
                    )
                }
                baseBitmap?.let { bmp ->
                    Image(
                        bitmap = bmp.asImageBitmap(),
                        contentDescription = null,
                        contentScale = ContentScale.FillBounds,
                        modifier = Modifier.fillMaxSize()
                    )
                }
                Canvas(
                    modifier = Modifier
                        .fillMaxSize()
                        .pointerInput(selectedColor, eraserMode) {
                            detectDragGestures(
                                onDragStart = { offset ->
                                    savedBanner = false
                                    activePoints = listOf(offset)
                                },
                                onDrag = { change, _ ->
                                    change.consume()
                                    activePoints = activePoints + change.position
                                },
                                onDragEnd = {
                                    if (activePoints.size >= 2) {
                                        strokes = strokes + InkStroke(
                                            points = activePoints,
                                            color = if (eraserMode) Color(0xFF14151A) else selectedColor,
                                            widthPx = if (eraserMode) 26f else 4.5f,
                                            eraser = eraserMode
                                        )
                                    }
                                    activePoints = emptyList()
                                }
                            )
                        }
                ) {
                    // Grille discrète de carnet si fond grille
                    if (!useGameBackground) {
                        val step = 36f
                        val gridColor = Color(0x16FFFFFF)
                        var x = step
                        while (x < size.width) {
                            drawLine(gridColor, Offset(x, 0f), Offset(x, size.height), strokeWidth = 1f)
                            x += step
                        }
                        var y = step
                        while (y < size.height) {
                            drawLine(gridColor, Offset(0f, y), Offset(size.width, y), strokeWidth = 1f)
                            y += step
                        }
                    }

                    fun drawStroke(pts: List<Offset>, col: Color, width: Float) {
                        if (pts.size < 2) return
                        val path = Path().apply {
                            moveTo(pts[0].x, pts[0].y)
                            for (i in 1 until pts.size) lineTo(pts[i].x, pts[i].y)
                        }
                        drawPath(
                            path = path,
                            color = col,
                            style = Stroke(width = width, cap = StrokeCap.Round, join = StrokeJoin.Round)
                        )
                    }
                    for (s in strokes) drawStroke(s.points, s.color, s.widthPx)
                    if (activePoints.size >= 2) {
                        drawStroke(
                            activePoints,
                            if (eraserMode) Color(0xFF14151A) else selectedColor,
                            if (eraserMode) 26f else 4.5f
                        )
                    }
                }
            }
        }
    }
}

/**
 * Loupe HD ×2.5 / ×3.5 sans flou pour lire confortablement les petits textes 320×200.
 */
@Composable
fun MagnifierOverlay(
    frame: Bitmap?,
    onAnnotateInNotebook: () -> Unit,
    onClose: () -> Unit
) {
    var zoom by remember { mutableFloatStateOf(2.5f) }
    var pan by remember { mutableStateOf(Offset.Zero) }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color(0xEE0B0C0F))
            .padding(14.dp)
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .clip(RoundedCornerShape(14.dp))
                .background(Color(0xFF17181D))
                .border(0.5.dp, Color(0x26FFFFFF), RoundedCornerShape(14.dp))
                .padding(10.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    Localization.androidString("and.magnifier.title"),
                    color = Color(0xFFF3F3F5),
                    fontSize = 14.sp,
                    fontWeight = FontWeight.Bold
                )
                Spacer(Modifier.weight(1f))
                OverlayChip("×2", zoom == 2f) { zoom = 2f }
                OverlayChip("×2.5", zoom == 2.5f) { zoom = 2.5f }
                OverlayChip("×3.5", zoom == 3.5f) { zoom = 3.5f }
                OverlayChip(Localization.androidString("and.magnifier.annotate"), false) { onAnnotateInNotebook() }
                OverlayChip("✕", false) { onClose() }
            }

            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .background(Color.Black)
                    .pointerInput(Unit) {
                        detectDragGestures { change, dragAmount ->
                            change.consume()
                            pan = Offset(
                                (pan.x + dragAmount.x).coerceIn(-700f, 700f),
                                (pan.y + dragAmount.y).coerceIn(-450f, 450f)
                            )
                        }
                    },
                contentAlignment = Alignment.Center
            ) {
                if (frame != null) {
                    Image(
                        bitmap = frame.asImageBitmap(),
                        contentDescription = null,
                        contentScale = ContentScale.Fit,
                        filterQuality = FilterQuality.None,
                        modifier = Modifier
                            .fillMaxSize()
                            .graphicsLayer(
                                scaleX = zoom,
                                scaleY = zoom,
                                translationX = pan.x,
                                translationY = pan.y
                            )
                    )
                }
            }
        }
    }
}

/**
 * Pellicule visuelle Time Machine : miniatures horodatées pour rembobiner en 1 tap.
 */
@Composable
fun TimeMachineOverlay(
    entries: List<TimeMachineEntry>,
    onCaptureNow: () -> Unit,
    onRestore: (TimeMachineEntry) -> Unit,
    onClose: () -> Unit
) {
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color(0xCC0A0A0D))
            .clickable(onClick = onClose),
        contentAlignment = Alignment.BottomCenter
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(16.dp)
                .clip(RoundedCornerShape(16.dp))
                .background(Color(0xFF18191E))
                .border(0.5.dp, Color(0x28FFFFFF), RoundedCornerShape(16.dp))
                .clickable(enabled = false) {}
                .padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    Localization.androidString("and.tm.title"),
                    color = Color(0xFFF3F3F5),
                    fontSize = 14.sp,
                    fontWeight = FontWeight.Bold
                )
                Spacer(Modifier.weight(1f))
                OverlayChip(Localization.androidString("and.tm.captureNow"), active = true) { onCaptureNow() }
                OverlayChip("✕", active = false) { onClose() }
            }

            if (entries.isEmpty()) {
                Text(
                    Localization.androidString("and.tm.empty"),
                    color = Color(0xFF9C9DA4),
                    fontSize = 12.sp,
                    modifier = Modifier.padding(vertical = 18.dp)
                )
            } else {
                LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    items(entries, key = { it.id }) { entry ->
                        val bmp = remember(entry.thumbFile.absolutePath) {
                            if (entry.thumbFile.exists()) BitmapFactory.decodeFile(entry.thumbFile.absolutePath) else null
                        }
                        Column(
                            modifier = Modifier
                                .width(176.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .background(Color(0xFF22232A))
                                .clickable { onRestore(entry) }
                                .padding(6.dp),
                            verticalArrangement = Arrangement.spacedBy(5.dp)
                        ) {
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(104.dp)
                                    .clip(RoundedCornerShape(7.dp))
                                    .background(Color.Black),
                                contentAlignment = Alignment.Center
                            ) {
                                if (bmp != null) {
                                    Image(
                                        bitmap = bmp.asImageBitmap(),
                                        contentDescription = null,
                                        contentScale = ContentScale.Crop,
                                        modifier = Modifier.fillMaxSize()
                                    )
                                }
                            }
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceBetween
                            ) {
                                Text(entry.formattedTime(), color = Color(0xFFF3F3F5), fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                                Text(
                                    if (entry.isAuto) "AUTO" else "MANUEL",
                                    color = if (entry.isAuto) Color(0xFF8EE6AD) else Color(0xFF84C2FF),
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.Bold
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

/**
 * Comparateur SoundFont à chaud + Enregistreur OST WAV 48 kHz.
 */
@Composable
fun AudioOstOverlay(
    repo: LibraryRepository,
    activeSoundfont: String,
    isRecordingOst: Boolean,
    onSelectSoundfont: (String) -> Unit,
    onToggleRecordOst: () -> Unit,
    onClose: () -> Unit
) {
    val installed = remember { repo.listSoundfonts() }
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color(0xCC0A0A0D))
            .clickable(onClick = onClose),
        contentAlignment = Alignment.Center
    ) {
        Column(
            modifier = Modifier
                .widthIn(max = 460.dp)
                .fillMaxWidth(0.86f)
                .clip(RoundedCornerShape(16.dp))
                .background(Color(0xFF18191E))
                .border(0.5.dp, Color(0x28FFFFFF), RoundedCornerShape(16.dp))
                .clickable(enabled = false) {}
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    Localization.androidString("and.ost.title"),
                    color = Color(0xFFF3F3F5),
                    fontSize = 14.sp,
                    fontWeight = FontWeight.Bold
                )
                OverlayChip("✕", false) { onClose() }
            }

            // Enregistreur OST WAV en direct
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .background(Color(0xFF22232A))
                    .padding(horizontal = 12.dp, vertical = 10.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(Modifier.weight(1f)) {
                    Text(Localization.androidString("and.ost.recTitle"), color = Color(0xFFF3F3F5), fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold)
                    Text("PCM 16-bit · 48 kHz WAV", color = Color(0xFF9C9DA4), fontSize = 10.5.sp)
                }
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(9.dp))
                        .background(if (isRecordingOst) Color(0xFFF79D9D) else Color(0xFF84C2FF))
                        .clickable(onClick = onToggleRecordOst)
                        .padding(horizontal = 12.dp, vertical = 7.dp)
                ) {
                    Text(
                        if (isRecordingOst) Localization.androidString("and.ost.stop") else Localization.androidString("and.ost.rec"),
                        color = if (isRecordingOst) Color(0xFF4A1010) else Color(0xFF062847),
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.Bold
                    )
                }
            }

            // Sélecteur rapide de SoundFont (.SF2)
            Text(Localization.androidString("and.ost.bank"), color = Color(0xFF9C9DA4), fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
            for (sf in installed) {
                val active = sf.name.equals(activeSoundfont, ignoreCase = true)
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(9.dp))
                        .background(if (active) Color(0xFF84C2FF) else Color(0xFF22232A))
                        .clickable { onSelectSoundfont(sf.name) }
                        .padding(horizontal = 12.dp, vertical = 9.dp),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        sf.name,
                        color = if (active) Color(0xFF062847) else Color(0xFFF3F3F5),
                        fontSize = 12.sp,
                        fontWeight = if (active) FontWeight.Bold else FontWeight.Medium
                    )
                    if (active) {
                        Text(Localization.androidString("and.audio.active"), color = Color(0xFF062847), fontSize = 11.sp, fontWeight = FontWeight.Bold)
                    }
                }
            }
            if (installed.size < AudioLibraryManager.catalog.size) {
                Text(
                    Localization.androidString("and.ost.moreInSettings"),
                    color = Color(0xFF9C9DA4),
                    fontSize = 10.5.sp
                )
            }
        }
    }
}

@Composable
private fun OverlayChip(text: String, active: Boolean, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(8.dp))
            .background(if (active) Color(0xFF84C2FF) else Color(0xFF25262E))
            .clickable(onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 6.dp)
    ) {
        Text(
            text = text,
            color = if (active) Color(0xFF062847) else Color(0xFFF3F3F5),
            fontSize = 11.5.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1
        )
    }
}
