package fr.stephan.mdosbox.core

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.net.HttpURLConnection
import java.net.URL

data class ReleaseUpdateInfo(
    val version: String,
    val apkUrl: String,
    val notes: String = ""
)

sealed class UpdateCheckResult {
    data object UpToDate : UpdateCheckResult()
    data class Available(val info: ReleaseUpdateInfo) : UpdateCheckResult()
    data class Failed(val message: String) : UpdateCheckResult()
}

object AppUpdater {
    const val REPO = "starbudweiser/mDOSBOX"
    private const val PREFS_NAME = "mdosbox_updater"
    private const val KEY_LAST_CHECK = "last_check_ms"
    private const val CHECK_INTERVAL_MS = 24L * 3600L * 1000L

    fun currentVersion(context: Context): String {
        return try {
            val info = context.packageManager.getPackageInfo(context.packageName, 0)
            info.versionName ?: "1.0.0"
        } catch (_: Exception) {
            "1.0.0"
        }
    }

    fun isNewerVersion(remote: String, current: String): Boolean {
        val r = remote.trim().trimStart('v', 'V').split("-", "+").first()
            .split(".").map { it.toIntOrNull() ?: 0 }
        val c = current.trim().trimStart('v', 'V').split("-", "+").first()
            .split(".").map { it.toIntOrNull() ?: 0 }
        val maxLen = maxOf(r.size, c.size)
        for (i in 0 until maxLen) {
            val rv = r.getOrElse(i) { 0 }
            val cv = c.getOrElse(i) { 0 }
            if (rv > cv) return true
            if (rv < cv) return false
        }
        return false
    }

    /** Seuls les fichiers publiés sur GitHub en HTTPS sont acceptés ; Android vérifie ensuite la signature de l'APK. */
    fun isTrustedDownloadUrl(url: String): Boolean {
        val u = try { URL(url) } catch (_: Exception) { return false }
        val host = u.host.lowercase()
        return u.protocol == "https" && (host == "github.com" || host.endsWith(".githubusercontent.com"))
    }

    fun shouldAutoCheck(context: Context): Boolean {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val last = prefs.getLong(KEY_LAST_CHECK, 0L)
        return System.currentTimeMillis() - last > CHECK_INTERVAL_MS
    }

    fun markChecked(context: Context) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putLong(KEY_LAST_CHECK, System.currentTimeMillis())
            .apply()
    }

    fun checkLatest(currentVer: String): UpdateCheckResult {
        return try {
            val url = URL("https://api.github.com/repos/$REPO/releases/latest")
            val conn = (url.openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 15_000
                readTimeout = 20_000
                setRequestProperty("Accept", "application/vnd.github+json")
                setRequestProperty("User-Agent", "mDOSBOX-Android/$currentVer")
            }
            if (conn.responseCode != 200) {
                return UpdateCheckResult.Failed("HTTP ${conn.responseCode}")
            }
            val body = conn.inputStream.bufferedReader().use { it.readText() }
            val json = JSONObject(body)
            val tag = json.optString("tag_name", "").trimStart('v', 'V')
            if (tag.isEmpty() || !isNewerVersion(tag, currentVer)) {
                return UpdateCheckResult.UpToDate
            }
            val assets = json.optJSONArray("assets")
            var apkUrl = ""
            if (assets != null) {
                for (i in 0 until assets.length()) {
                    val a = assets.optJSONObject(i) ?: continue
                    val name = a.optString("name", "")
                    if (name.endsWith(".apk", ignoreCase = true)) {
                        apkUrl = a.optString("browser_download_url", "")
                        if (name.contains("arm64", ignoreCase = true)) break
                    }
                }
            }
            if (apkUrl.isEmpty() || !isTrustedDownloadUrl(apkUrl)) {
                return UpdateCheckResult.UpToDate
            }
            UpdateCheckResult.Available(
                ReleaseUpdateInfo(
                    version = tag,
                    apkUrl = apkUrl,
                    notes = json.optString("body", "")
                )
            )
        } catch (e: Exception) {
            UpdateCheckResult.Failed(e.localizedMessage ?: "Network error")
        }
    }

    fun downloadAndPromptInstall(
        context: Context,
        info: ReleaseUpdateInfo,
        onProgress: (Int) -> Unit,
        onFinished: (Boolean, String?) -> Unit
    ) {
        Thread {
            try {
                val updatesDir = File(context.cacheDir, "updates").apply { mkdirs() }
                val outFile = File(updatesDir, "mDOSBOX-${info.version}.apk")
                val conn = (URL(info.apkUrl).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 20_000
                    readTimeout = 30_000
                    instanceFollowRedirects = true
                }
                if (!isTrustedDownloadUrl(info.apkUrl) || conn.responseCode != 200) {
                    onFinished(false, "HTTP ${conn.responseCode}")
                    return@Thread
                }
                val total = conn.contentLengthLong.coerceAtLeast(1L)
                var downloaded = 0L
                conn.inputStream.use { input ->
                    FileOutputStream(outFile).use { output ->
                        val buf = ByteArray(16_384)
                        while (true) {
                            val n = input.read(buf)
                            if (n <= 0) break
                            output.write(buf, 0, n)
                            downloaded += n
                            onProgress(((downloaded * 100L) / total).toInt().coerceIn(0, 100))
                        }
                    }
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !context.packageManager.canRequestPackageInstalls()) {
                    val permIntent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES).apply {
                        data = Uri.parse("package:${context.packageName}")
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    context.startActivity(permIntent)
                    onFinished(false, "perm")
                    return@Thread
                }

                val apkUri = FileProvider.getUriForFile(
                    context,
                    "${context.packageName}.fileprovider",
                    outFile
                )
                val installIntent = Intent(Intent.ACTION_VIEW).apply {
                    setDataAndType(apkUri, "application/vnd.android.package-archive")
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                context.startActivity(installIntent)
                onFinished(true, null)
            } catch (e: Exception) {
                File(File(context.cacheDir, "updates"), "mDOSBOX-${info.version}.apk").delete()
                onFinished(false, e.localizedMessage ?: "Download error")
            }
        }.start()
    }
}
