package com.alaadev.studiopro

import android.Manifest
import android.app.PictureInPictureParams
import android.app.PendingIntent
import android.app.RemoteAction
import android.content.BroadcastReceiver
import android.content.IntentFilter
import android.graphics.drawable.Icon
import android.content.ComponentName
import android.content.Context
import android.content.res.Configuration
import android.media.AudioManager
import android.util.Rational
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.ParcelFileDescriptor
import android.provider.OpenableColumns
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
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

    // v5: launcher shortcut extras waiting for Dart (cold start).
    private var pendingShortcut: Map<String, String>? = null

    // Kept so onPictureInPictureModeChanged can notify Dart.
    private var nativeChannel: MethodChannel? = null

    // Pending POST_NOTIFICATIONS request (API 33+), completed in
    // onRequestPermissionsResult.
    private var pendingPermissionResult: MethodChannel.Result? = null

    // ---- v5 ProPlayer v2: auto-PiP + PiP play/pause action ----
    // Set from Dart via "setPlayerPipState" while a non-compact video
    // player is mounted; cleared (enabled=false) on player dispose.
    private var pipAutoEnabled = false
    private var pipPlaying = false
    private var pipAspectW = 16
    private var pipAspectH = 9
    private var pipReceiverRegistered = false

    private val pipActionReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent?.action == PIP_ACTION) {
                try {
                    nativeChannel?.invokeMethod(
                        "onPipAction", mapOf("action" to "togglePlay")
                    )
                } catch (_: Exception) {
                }
            }
        }
    }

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
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.alaadev.studiopro/native"
        )
        // Let the job foreground service reach Dart (cancel/open events).
        // A fresh engine means Dart must re-confirm its handler before
        // queued events are delivered (see JobNativeEvents).
        nativeChannel = channel
        JobNativeEvents.channel = channel
        JobNativeEvents.dartReady = false
        registerPipActionReceiver()
        channel.setMethodCallHandler { call, result ->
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
                "consumeShortcut" -> {
                    val shortcut = pendingShortcut
                    pendingShortcut = null
                    result.success(shortcut)
                }
                "consumeSharedFile" -> {
                    val shared = pendingShared
                    pendingShared = null
                    result.success(shared)
                }
                // ---- v4 stage 5 additions ----
                "renderPdfPageBytes" -> {
                    val path = call.argument<String>("path")
                    val page = call.argument<Int>("page") ?: 0
                    val width = call.argument<Int>("width") ?: 1240
                    val format = call.argument<String>("format") ?: "png"
                    if (path == null) {
                        result.error("bad_args", "path is required", null)
                    } else {
                        thread {
                            try {
                                val bytes = renderPdfPageBytes(path, page, width, format)
                                runOnUiThread { result.success(bytes) }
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
                "jobStart" -> {
                    val jobId = call.argument<String>("jobId")
                    val title = call.argument<String>("title") ?: "عملية"
                    val stage = call.argument<String>("stage")
                    result.success(
                        jobId != null && JobForegroundService.start(
                            this, jobId, title, stage,
                            toolId = call.argument<String>("toolId"),
                            kind = call.argument<String>("kind"),
                            outputKind = call.argument<String>("outputKind"),
                            outputPath = call.argument<String>("outputPath"),
                            startedAtMs = (call.argument<Number>("startedAtMs"))
                                ?.toLong(),
                        )
                    )
                }
                "jobUpdate" -> {
                    val jobId = call.argument<String>("jobId")
                    val progress = call.argument<Double>("progress")
                    val stage = call.argument<String>("stage")
                    result.success(
                        jobId != null && JobForegroundService.update(
                            this, jobId, progress, stage,
                            outputPath = call.argument<String>("outputPath"),
                            status = call.argument<String>("status"),
                        )
                    )
                }
                "jobFinish" -> {
                    val jobId = call.argument<String>("jobId")
                    val title = call.argument<String>("title") ?: "عملية"
                    val success = call.argument<Boolean>("success") ?: true
                    val message = call.argument<String>("message")
                    result.success(
                        jobId != null && JobForegroundService.finish(
                            this, jobId, title, success, message,
                            status = call.argument<String>("status"),
                            outputPath = call.argument<String>("outputPath"),
                        )
                    )
                }
                "flushPendingJobEvents" -> {
                    JobNativeEvents.flush()
                    result.success(true)
                }
                "requestNotificationPermission" -> {
                    requestNotificationPermission(result)
                }
                "notificationPermissionStatus" -> {
                    result.success(notificationPermissionStatus())
                }
                "openBatterySettings" -> {
                    result.success(openBatterySettings())
                }
                "keepScreenOn", "setKeepScreenOn" -> {
                    val on = call.argument<Boolean>("on") ?: false
                    result.success(setKeepScreenOn(on))
                }
                "getVolume" -> result.success(getVolume())
                "setVolume" -> {
                    val v = call.argument<Double>("value")
                    result.success(v != null && setVolume(v))
                }
                "getBrightness" -> result.success(getBrightness())
                "setBrightness" -> {
                    val v = call.argument<Double>("value")
                    result.success(v != null && setBrightness(v))
                }
                "isPipSupported" -> result.success(isPipSupported())
                "enterPip" -> {
                    val w = call.argument<Int>("aspectW") ?: 16
                    val h = call.argument<Int>("aspectH") ?: 9
                    result.success(enterPip(w, h))
                }
                "openAutoStartSettings" -> result.success(openAutoStartSettings())
                "setPlayerPipState" -> {
                    pipAutoEnabled = call.argument<Boolean>("enabled") ?: false
                    pipPlaying = call.argument<Boolean>("playing") ?: false
                    pipAspectW = call.argument<Int>("aspectW") ?: 16
                    pipAspectH = call.argument<Int>("aspectH") ?: 9
                    result.success(updatePipParams())
                }
                "jobRecordsDir" -> result.success(
                    JobRecordStore.dir(this).absolutePath
                )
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
        // Tapped a job notification: tell Dart to open that job. Queued in
        // JobNativeEvents if the engine/handler is not ready yet.
        // v5: launcher shortcut (static shortcuts.xml). Extras are stored
        // for Dart to consume; warm starts also emit an event.
        val shortcutAction = intent.getStringExtra("alaa.shortcut.action")
        if (shortcutAction != null) {
            val extras = mapOf(
                "alaa.shortcut.action" to shortcutAction,
                "alaa.shortcut.tool_id" to
                    (intent.getStringExtra("alaa.shortcut.tool_id") ?: "")
            )
            intent.removeExtra("alaa.shortcut.action")
            intent.removeExtra("alaa.shortcut.tool_id")
            pendingShortcut = extras
            try {
                flutterEngine?.dartExecutor?.binaryMessenger?.let { messenger ->
                    io.flutter.plugin.common.MethodChannel(
                        messenger, "com.alaadev.studiopro/native"
                    ).invokeMethod("onShortcut", extras)
                }
            } catch (e: Exception) {
                // Cold start: Dart will consumeShortcut() instead.
            }
            return
        }
        val openJobId = intent.getStringExtra(JobForegroundService.EXTRA_OPEN_JOB_ID)
        if (openJobId != null) {
            intent.removeExtra(JobForegroundService.EXTRA_OPEN_JOB_ID)
            JobNativeEvents.emit("onOpenJob", openJobId)
            return
        }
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

    // ---- v4 stage 5 helpers ----

    /**
     * Renders one PDF page to encoded bytes in memory (PNG or JPEG) for
     * the v4 reader/page picker. Width is clamped to 100..4000 px.
     * Throws SecurityException for password-protected files, matching
     * renderPdfPage's 'password' error contract.
     */
    private fun renderPdfPageBytes(
        path: String,
        pageIndex: Int,
        widthPx: Int,
        format: String
    ): ByteArray {
        val width = widthPx.coerceIn(100, 4000)
        val fd = ParcelFileDescriptor.open(
            File(path), ParcelFileDescriptor.MODE_READ_ONLY
        )
        fd.use {
            val renderer = PdfRenderer(it)
            try {
                val index = pageIndex.coerceIn(0, renderer.pageCount - 1)
                val page = renderer.openPage(index)
                try {
                    val scale = width.toFloat() / page.width.toFloat()
                    val heightPx = (page.height * scale).toInt().coerceAtLeast(1)
                    val bitmap = Bitmap.createBitmap(
                        width, heightPx, Bitmap.Config.ARGB_8888
                    )
                    try {
                        val canvas = Canvas(bitmap)
                        canvas.drawColor(Color.WHITE)
                        page.render(
                            bitmap, null, null,
                            PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY
                        )
                        val stream = ByteArrayOutputStream()
                        if (format.equals("jpeg", ignoreCase = true) ||
                            format.equals("jpg", ignoreCase = true)
                        ) {
                            bitmap.compress(Bitmap.CompressFormat.JPEG, 85, stream)
                        } else {
                            bitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)
                        }
                        return stream.toByteArray()
                    } finally {
                        bitmap.recycle()
                    }
                } finally {
                    page.close()
                }
            } finally {
                renderer.close()
            }
        }
    }

    private fun notificationPermissionStatus(): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return "granted"
        }
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            return "granted"
        }
        val asked = getSharedPreferences("jobs_native", MODE_PRIVATE)
            .getBoolean("notif_asked", false)
        return if (asked) "denied" else "notDetermined"
    }

    private fun requestNotificationPermission(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            result.success(true)
            return
        }
        if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        ) {
            result.success(true)
            return
        }
        getSharedPreferences("jobs_native", MODE_PRIVATE)
            .edit().putBoolean("notif_asked", true).apply()
        pendingPermissionResult?.success(false)
        pendingPermissionResult = result
        requestPermissions(
            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
            REQUEST_NOTIFICATIONS
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_NOTIFICATIONS) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
        }
    }

    private fun openBatterySettings(): Boolean {
        // We do not hold REQUEST_IGNORE_BATTERY_OPTIMIZATIONS; this only
        // opens the system list so the user can exempt the app manually.
        return try {
            startActivity(
                Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
            )
            true
        } catch (e: Exception) {
            try {
                startActivity(Intent(Settings.ACTION_SETTINGS))
                true
            } catch (e2: Exception) {
                false
            }
        }
    }

    // ---- player / reader native helpers (part 3) ----

    /** FLAG_KEEP_SCREEN_ON for the player (while playing) and the PDF
     * reader (while reading). Always safe; returns false only on error. */
    private fun setKeepScreenOn(on: Boolean): Boolean = try {
        runOnUiThread {
            if (on) {
                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            } else {
                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            }
        }
        true
    } catch (_: Exception) {
        false
    }

    override fun onPause() {
        super.onPause()
        // Release keep-screen-on when the app leaves the foreground,
        // EXCEPT in PiP where the activity is paused but still visible
        // and playing. Dart re-applies it on resume if still playing.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N ||
            !isInPictureInPictureMode
        ) {
            try {
                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            } catch (_: Exception) {
            }
        }
    }

    private fun audioManager(): AudioManager? =
        getSystemService(Context.AUDIO_SERVICE) as? AudioManager

    /** Music-stream volume as 0..1, or -1.0 if unavailable. */
    private fun getVolume(): Double = try {
        val am = audioManager() ?: return -1.0
        val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        if (max <= 0) -1.0
        else am.getStreamVolume(AudioManager.STREAM_MUSIC).toDouble() / max
    } catch (_: Exception) {
        -1.0
    }

    /** Set music-stream volume from 0..1 (no system UI shown). */
    private fun setVolume(value: Double): Boolean = try {
        val am = audioManager() ?: return false
        val max = am.getStreamMaxVolume(AudioManager.STREAM_MUSIC)
        if (max <= 0) return false
        val target = (value.coerceIn(0.0, 1.0) * max).toInt().coerceIn(0, max)
        am.setStreamVolume(AudioManager.STREAM_MUSIC, target, 0)
        true
    } catch (_: Exception) {
        false
    }

    /**
     * Window brightness for THIS app only (no permission needed):
     * 0.01..1.0, or -1.0 when following the system setting.
     */
    private fun getBrightness(): Double = try {
        window.attributes.screenBrightness.toDouble()
    } catch (_: Exception) {
        -1.0
    }

    /** [value] < 0 restores the system brightness for this window. */
    private fun setBrightness(value: Double): Boolean = try {
        runOnUiThread {
            val attrs = window.attributes
            attrs.screenBrightness = if (value < 0) {
                WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
            } else {
                value.coerceIn(0.01, 1.0).toFloat()
            }
            window.attributes = attrs
        }
        true
    } catch (_: Exception) {
        false
    }

    private fun isPipSupported(): Boolean = try {
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            packageManager.hasSystemFeature(
                PackageManager.FEATURE_PICTURE_IN_PICTURE
            )
    } catch (_: Exception) {
        false
    }

    /**
     * Enter picture-in-picture (Android 8+). Aspect ratio is clamped to
     * the range Android accepts (~0.42..2.39). Returns false when PiP is
     * unsupported so Dart can show a clear Arabic fallback message.
     */
    private fun enterPip(aspectW: Int, aspectH: Int): Boolean {
        if (!isPipSupported()) return false
        return try {
            var w = aspectW.coerceAtLeast(1)
            var h = aspectH.coerceAtLeast(1)
            val ratio = w.toDouble() / h
            when {
                ratio > 2.39 -> { w = 239; h = 100 }
                ratio < 0.42 -> { w = 42; h = 100 }
            }
            enterPictureInPictureMode(pipParams(w, h))
        } catch (_: Exception) {
            false
        }
    }

    // Two-arg variant (API 26+, same floor as PiP itself); the one-arg
    // variant is deprecated. Never called below API 26.
    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        // Dart hides player controls while in PiP and restores them (and
        // keep-screen-on, if still playing) when returning.
        try {
            nativeChannel?.invokeMethod(
                "onPipModeChanged",
                mapOf("inPip" to isInPictureInPictureMode),
            )
        } catch (_: Exception) {
        }
    }

    // ---- v5 ProPlayer v2 helpers ----

    private fun registerPipActionReceiver() {
        if (pipReceiverRegistered) return
        try {
            val filter = IntentFilter(PIP_ACTION)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(pipActionReceiver, filter, RECEIVER_NOT_EXPORTED)
            } else {
                @Suppress("UnspecifiedRegisterReceiverFlag")
                registerReceiver(pipActionReceiver, filter)
            }
            pipReceiverRegistered = true
        } catch (_: Exception) {
        }
    }

    override fun onDestroy() {
        if (pipReceiverRegistered) {
            try {
                unregisterReceiver(pipActionReceiver)
            } catch (_: Exception) {
            }
            pipReceiverRegistered = false
        }
        super.onDestroy()
    }

    /**
     * PiP params with clamped aspect ratio, a play/pause RemoteAction
     * (icon follows [pipPlaying]), and — Android 12+ — auto-enter
     * enabled exactly while Dart says a video is playing and auto-PiP
     * is on. Only called on API 26+ (PiP floor).
     */
    private fun pipParams(aspectW: Int, aspectH: Int): PictureInPictureParams {
        var w = aspectW.coerceAtLeast(1)
        var h = aspectH.coerceAtLeast(1)
        val ratio = w.toDouble() / h
        when {
            ratio > 2.39 -> { w = 239; h = 100 }
            ratio < 0.42 -> { w = 42; h = 100 }
        }
        val builder = PictureInPictureParams.Builder()
            .setAspectRatio(Rational(w, h))
        try {
            val intent = Intent(PIP_ACTION).setPackage(packageName)
            val pending = PendingIntent.getBroadcast(
                this, PIP_REQUEST_CODE, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or
                    PendingIntent.FLAG_IMMUTABLE
            )
            val iconRes = if (pipPlaying) {
                android.R.drawable.ic_media_pause
            } else {
                android.R.drawable.ic_media_play
            }
            val title = if (pipPlaying) "إيقاف مؤقت" else "تشغيل"
            builder.setActions(
                listOf(
                    RemoteAction(
                        Icon.createWithResource(this, iconRes),
                        title, title, pending
                    )
                )
            )
        } catch (_: Exception) {
            // PiP without the action button is still fine.
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            try {
                builder.setAutoEnterEnabled(pipAutoEnabled && pipPlaying)
            } catch (_: Exception) {
            }
        }
        return builder.build()
    }

    /** Push current PiP params (action icon / auto-enter / aspect). */
    private fun updatePipParams(): Boolean {
        if (!isPipSupported()) return false
        return try {
            setPictureInPictureParams(pipParams(pipAspectW, pipAspectH))
            true
        } catch (_: Exception) {
            false
        }
    }

    /**
     * Leaving the app (Home / recents) while a video is playing and
     * auto-PiP is enabled: shrink into PiP instead of pausing.
     * Android 12+ may already do this via setAutoEnterEnabled; the
     * isInPictureInPictureMode guard makes the double path harmless.
     * The job foreground service is untouched by this.
     */
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (pipAutoEnabled && pipPlaying && isPipSupported() &&
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            !isInPictureInPictureMode
        ) {
            enterPip(pipAspectW, pipAspectH)
        }
    }

    /**
     * Open the OEM auto-start / background-management screen when one is
     * known (Xiaomi, Oppo/Realme, Samsung, Huawei/Honor), else fall back
     * to this app's system settings page, then battery settings, then
     * the general settings. Returns which target actually opened:
     * "autostart" | "appSettings" | "battery" | "settings" | "none".
     * Opening a screen never guarantees background survival — Dart must
     * not promise that to the user.
     */
    private fun openAutoStartSettings(): String {
        val vendor = (Build.MANUFACTURER + " " + Build.BRAND).lowercase()
        val candidates = mutableListOf<Pair<String, String>>()
        when {
            "xiaomi" in vendor || "redmi" in vendor || "poco" in vendor ->
                candidates += "com.miui.securitycenter" to
                    "com.miui.permcenter.autostart.AutoStartManagementActivity"
            "oppo" in vendor || "realme" in vendor || "oneplus" in vendor -> {
                candidates += "com.coloros.safecenter" to
                    "com.coloros.safecenter.permission.startup.StartupAppListActivity"
                candidates += "com.oppo.safe" to
                    "com.oppo.safe.permission.startup.StartupAppListActivity"
                candidates += "com.coloros.safecenter" to
                    "com.coloros.safecenter.startupapp.StartupAppListActivity"
            }
            "samsung" in vendor -> {
                candidates += "com.samsung.android.lool" to
                    "com.samsung.android.sm.ui.battery.BatteryActivity"
                candidates += "com.samsung.android.sm" to
                    "com.samsung.android.sm.ui.battery.BatteryActivity"
            }
            "huawei" in vendor || "honor" in vendor -> {
                candidates += "com.huawei.systemmanager" to
                    "com.huawei.systemmanager.startupmgr.ui.StartupNormalAppListActivity"
                candidates += "com.huawei.systemmanager" to
                    "com.huawei.systemmanager.optimize.process.ProtectActivity"
            }
        }
        for ((pkg, cls) in candidates) {
            try {
                startActivity(
                    Intent().setComponent(ComponentName(pkg, cls))
                )
                return "autostart"
            } catch (_: Exception) {
                // Try the next candidate / fallback below.
            }
        }
        try {
            startActivity(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.parse("package:$packageName"),
                )
            )
            return "appSettings"
        } catch (_: Exception) {
        }
        if (openBatterySettings()) return "battery"
        return "none"
    }

    private companion object {
        const val REQUEST_NOTIFICATIONS = 4101
        const val PIP_ACTION = "com.alaadev.studiopro.PIP_ACTION"
        const val PIP_REQUEST_CODE = 4102
    }
}
