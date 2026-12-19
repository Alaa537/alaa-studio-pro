package com.alaadev.studiopro

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import kotlin.concurrent.thread

/**
 * Native bridge for Alaa Studio Pro:
 *  - renders PDF pages with Android's built-in PdfRenderer (offline),
 *  - opens external links (Telegram) in the user's browser/app,
 *  - receives files opened/shared into the app (VIEW / SEND intents).
 * The app itself never uses the network and has no INTERNET permission.
 */
class MainActivity : FlutterActivity() {

    private var pendingShared: Map<String, String>? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIncomingIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.alaadev.studiopro/native"
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "pdfPageCount" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("bad_args", "path is required", null)
                    } else {
                        thread {
                            try {
                                val count = pdfPageCount(path)
                                runOnUiThread { result.success(count) }
                            } catch (e: SecurityException) {
                                runOnUiThread {
                                    result.error("password", e.message, null)
                                }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error("render_failed", e.message, null)
                                }
                            }
                        }
                    }
                }
                "renderPdfPage" -> {
                    val path = call.argument<String>("path")
                    val page = call.argument<Int>("page") ?: 0
                    val out = call.argument<String>("out")
                    val width = call.argument<Int>("width") ?: 1240
                    if (path == null || out == null) {
                        result.error("bad_args", "path and out are required", null)
                    } else {
                        thread {
                            try {
                                val count = renderPdfPage(path, page, out, width)
                                runOnUiThread { result.success(count) }
                            } catch (e: SecurityException) {
                                runOnUiThread {
                                    result.error("password", e.message, null)
                                }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error("render_failed", e.message, null)
                                }
                            }
                        }
                    }
                }
                "openUrl" -> {
                    val url = call.argument<String>("url")
                    if (url == null) {
                        result.success(false)
                    } else {
                        try {
                            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                }
                "consumeSharedFile" -> {
                    val shared = pendingShared
                    pendingShared = null
                    result.success(shared)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun pdfPageCount(path: String): Int {
        val fd = ParcelFileDescriptor.open(
            File(path), ParcelFileDescriptor.MODE_READ_ONLY
        )
        fd.use {
            val renderer = PdfRenderer(it)
            val count = renderer.pageCount
            renderer.close()
            return count
        }
    }

    private fun renderPdfPage(
        path: String,
        pageIndex: Int,
        outPath: String,
        widthPx: Int
    ): Int {
        val fd = ParcelFileDescriptor.open(
            File(path), ParcelFileDescriptor.MODE_READ_ONLY
        )
        fd.use {
            val renderer = PdfRenderer(it)
            try {
                val count = renderer.pageCount
                val index = pageIndex.coerceIn(0, count - 1)
                val page = renderer.openPage(index)
                try {
                    val scale = widthPx.toFloat() / page.width.toFloat()
                    val heightPx = (page.height * scale).toInt().coerceAtLeast(1)
                    val bitmap = Bitmap.createBitmap(
                        widthPx, heightPx, Bitmap.Config.ARGB_8888
                    )
                    val canvas = Canvas(bitmap)
                    canvas.drawColor(Color.WHITE)
                    page.render(
                        bitmap, null, null,
                        PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY
                    )
                    val outFile = File(outPath)
                    outFile.parentFile?.mkdirs()
                    FileOutputStream(outFile).use { stream ->
                        bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)
                    }
                    bitmap.recycle()
                } finally {
                    page.close()
                }
                return count
            } finally {
                renderer.close()
            }
        }
    }

    private fun handleIncomingIntent(intent: Intent?) {
        if (intent == null) return
        val uri: Uri? = when (intent.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND -> {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
            }
            else -> null
        }
        if (uri == null) return
        thread {
            try {
                val mime = contentResolver.getType(uri) ?: intent.type ?: ""
                val name = queryDisplayName(uri) ?: "shared_file"
                val dir = File(cacheDir, "shared")
                dir.mkdirs()
                val safeName = name.replace(Regex("[^A-Za-z0-9._-]"), "_")
                val dest = File(dir, safeName)
                val input = contentResolver.openInputStream(uri)
                if (input != null) {
                    input.use { stream ->
                        FileOutputStream(dest).use { out ->
                            stream.copyTo(out)
                        }
                    }
                    pendingShared = mapOf(
                        "path" to dest.absolutePath,
                        "mime" to mime,
                        "name" to name
                    )
                }
            } catch (e: Exception) {
                // If copying fails the app simply opens normally.
                pendingShared = null
            }
        }
    }

    private fun queryDisplayName(uri: Uri): String? {
        return try {
            contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (index >= 0 && cursor.moveToFirst()) {
                    cursor.getString(index)
                } else {
                    null
                }
            }
        } catch (e: Exception) {
            null
        }
    }
}
