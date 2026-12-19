package com.alaadev.studiopro

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File

/**
 * Bridge for native → Dart job events (cancel tapped in a notification,
 * notification body tapped). The MethodChannel is owned by MainActivity;
 * events that arrive before Dart installed its handler (or while the
 * activity/engine is gone) are queued here and flushed by
 * [JobNativeEvents.flush] when Dart asks ('flushPendingJobEvents').
 *
 * Engine-retention note: we intentionally do NOT cache the FlutterEngine
 * in an Application class. Without that, retaining the engine past the
 * activity would leak a second Dart isolate on relaunch. This service
 * (stopWithTask=false) + a partial WakeLock keep the process alive while
 * backgrounded; if the task is swiped away the Dart isolate dies, native
 * FFmpeg threads may still finish the file, and JobManager.init()
 * reconciles persisted job metadata on next launch.
 */
object JobNativeEvents {
    @Volatile
    var channel: MethodChannel? = null

    /**
     * True once Dart confirmed its handler is installed (it calls
     * 'flushPendingJobEvents' from NativeBridge.ensureJobHandlersInstalled).
     * Until then events are queued — invoking a channel with no Dart-side
     * handler would silently drop them. Reset when a new engine attaches.
     */
    @Volatile
    var dartReady: Boolean = false

    private val pending = mutableListOf<Pair<String, String>>()
    private val mainHandler = Handler(Looper.getMainLooper())

    @Synchronized
    fun emit(method: String, jobId: String) {
        val ch = channel
        if (ch == null || !dartReady) {
            pending.add(method to jobId)
            return
        }
        mainHandler.post { ch.invokeMethod(method, mapOf("jobId" to jobId)) }
    }

    @Synchronized
    fun flush() {
        dartReady = true
        val ch = channel ?: return
        if (pending.isEmpty()) return
        val copy = pending.toList()
        pending.clear()
        mainHandler.post {
            for ((method, jobId) in copy) {
                ch.invokeMethod(method, mapOf("jobId" to jobId))
            }
        }
    }
}

/**
 * Durable per-job JSON records — the Kotlin↔Dart contract for surviving
 * process death (part 5).
 *
 * Location: `<filesDir>/job_records/<sanitized-job-id>.json`
 * (Dart learns the directory via NativeBridge.jobRecordsDir()).
 *
 * Format (version 1):
 * {
 *   "version": 1, "id": "...", "title": "Arabic title",
 *   "toolId": "vid_compress", "kind": "ffmpeg|pdf|image|other",
 *   "outputKind": "video|pdf|image|audio|text" | null,
 *   "outputPath": "/abs/path" | null,
 *   "startedAtMs": 123, "updatedAtMs": 123,
 *   "status": "running|completed|failed|cancelled",
 *   "message": "optional Arabic note" | null
 * }
 *
 * Who writes when (Kotlin is the only writer; Dart only reads+deletes):
 * - jobStart            -> status "running" (outputPath may still be null)
 * - jobUpdate with a new outputPath (Dart ctx.setOutputPath)
 *                       -> same record, outputPath filled in
 * - jobFinish           -> "completed" | "failed" | "cancelled"
 * - cancel tapped in the progress notification -> "cancelled" immediately,
 *   even if the Dart isolate is already dead
 * - onTimeout (Android 15 dataSync cap)        -> "failed"
 * - onTaskRemoved       -> stays "running" (work may still finish
 *   natively; only updatedAtMs moves)
 *
 * If the isolate/process is killed mid-job nobody can observe the exact
 * completion moment, so the record stays "running" and Dart's reconcile
 * on next launch decides from the output file itself: existing non-empty
 * output -> register in library + done; missing/zero-size -> failed;
 * "cancelled" -> cancelled (never registered, even if a partial file
 * exists). Dart deletes each record after reconciling it.
 *
 * Writes are atomic (tmp file + rename) and best-effort: a failed record
 * write must never break processing or notifications.
 */
object JobRecordStore {
    fun dir(context: Context): File = File(context.filesDir, "job_records")

    private fun fileFor(context: Context, jobId: String): File {
        val safe = jobId.replace(Regex("[^A-Za-z0-9._-]"), "_")
        return File(dir(context), "$safe.json")
    }

    @Synchronized
    fun write(
        context: Context,
        jobId: String,
        title: String?,
        status: String,
        toolId: String? = null,
        kind: String? = null,
        outputKind: String? = null,
        outputPath: String? = null,
        startedAtMs: Long? = null,
        message: String? = null,
    ) {
        try {
            val target = fileFor(context, jobId)
            target.parentFile?.mkdirs()
            // Preserve fields the caller did not supply (e.g. outputPath
            // learned earlier) by merging over the previous record.
            val json = try {
                if (target.exists()) JSONObject(target.readText())
                else JSONObject()
            } catch (_: Exception) {
                JSONObject()
            }
            val now = System.currentTimeMillis()
            json.put("version", 1)
            json.put("id", jobId)
            if (title != null) json.put("title", title)
            else if (!json.has("title")) json.put("title", "عملية")
            if (toolId != null) json.put("toolId", toolId)
            if (kind != null) json.put("kind", kind)
            if (outputKind != null) json.put("outputKind", outputKind)
            if (outputPath != null) json.put("outputPath", outputPath)
            if (startedAtMs != null) json.put("startedAtMs", startedAtMs)
            else if (!json.has("startedAtMs")) json.put("startedAtMs", now)
            json.put("updatedAtMs", now)
            json.put("status", status)
            if (message != null) json.put("message", message)
            val tmp = File(target.parentFile, target.name + ".tmp")
            tmp.writeText(json.toString())
            if (!tmp.renameTo(target)) {
                target.writeText(json.toString())
                tmp.delete()
            }
        } catch (_: Exception) {
            // Best-effort only.
        }
    }
}

/**
 * Foreground service that keeps long processing jobs (FFmpeg/PDF/image)
 * alive while Alaa Studio Pro is in the background.
 *
 * - Type dataSync (declared in the manifest), stopWithTask=false.
 * - Two notification channels: jobs_progress (low importance, silent
 *   ongoing progress) and jobs_done (high importance, success/failure).
 * - Arabic progress notification with percentage, stage, a cancel action
 *   (forwarded to Dart via [JobNativeEvents]) and a tap action that opens
 *   the app on that job.
 * - Progress updates are throttled to at most 2/second per job, with a
 *   trailing update so the final value is never lost.
 * - A partial WakeLock is held only while jobs are active and is always
 *   released (empty queue, onDestroy, onTimeout), with a hard timeout as
 *   a backstop.
 * - Android 15 caps dataSync foreground services at ~6h per day;
 *   [onTimeout] then cancels the jobs in Dart and stops cleanly.
 *
 * Framework Notification APIs only — no androidx.core dependency needed.
 */
class JobForegroundService : Service() {

    private data class JobInfo(
        val id: String,
        var title: String,
        var progress: Float = -1f, // -1 = indeterminate, else 0..1
        var stage: String? = null,
        var outputPath: String? = null,
    )

    private val jobs = LinkedHashMap<String, JobInfo>()
    private val handler = Handler(Looper.getMainLooper())
    private val lastNotifyAt = HashMap<String, Long>()
    private val trailingUpdates = HashMap<String, Runnable>()
    private var wakeLock: PowerManager.WakeLock? = null
    private var foregroundStarted = false

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        createChannels(this)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_START, ACTION_UPDATE -> {
                val id = intent.getStringExtra(EXTRA_JOB_ID)
                if (id != null) {
                    val info = jobs.getOrPut(id) {
                        JobInfo(id, intent.getStringExtra(EXTRA_TITLE) ?: "عملية")
                    }
                    intent.getStringExtra(EXTRA_TITLE)?.let { info.title = it }
                    if (intent.hasExtra(EXTRA_PROGRESS)) {
                        info.progress = intent.getFloatExtra(EXTRA_PROGRESS, -1f)
                    }
                    intent.getStringExtra(EXTRA_STAGE)?.let { info.stage = it }
                    intent.getStringExtra(EXTRA_OUTPUT_PATH)?.let {
                        info.outputPath = it
                    }
                    if (intent.action == ACTION_START) {
                        JobRecordStore.write(
                            this, id, info.title, status = "running",
                            toolId = intent.getStringExtra(EXTRA_TOOL_ID),
                            kind = intent.getStringExtra(EXTRA_KIND),
                            outputKind = intent.getStringExtra(EXTRA_OUTPUT_KIND),
                            outputPath = info.outputPath,
                            startedAtMs = intent.getLongExtra(
                                EXTRA_STARTED_AT_MS, 0L
                            ).takeIf { it > 0 },
                        )
                    } else if (intent.hasExtra(EXTRA_OUTPUT_PATH)) {
                        JobRecordStore.write(
                            this, id, info.title, status = "running",
                            outputPath = info.outputPath,
                        )
                    }
                    acquireWakeLock()
                    refreshNotifications(info.id)
                }
            }
            ACTION_FINISH -> {
                val id = intent.getStringExtra(EXTRA_JOB_ID)
                if (id != null) {
                    finishJob(
                        id = id,
                        title = intent.getStringExtra(EXTRA_TITLE),
                        success = intent.getBooleanExtra(EXTRA_SUCCESS, true),
                        message = intent.getStringExtra(EXTRA_MESSAGE),
                        status = intent.getStringExtra(EXTRA_STATUS),
                        outputPath = intent.getStringExtra(EXTRA_OUTPUT_PATH),
                    )
                }
            }
            ACTION_CANCEL -> {
                val id = intent.getStringExtra(EXTRA_JOB_ID)
                if (id != null) {
                    // Dart owns cancellation (it holds the runner + cleanup
                    // callback); it will call jobFinish when settled. If
                    // Dart is gone, the queued event + reconciliation on
                    // next launch still resolve the job.
                    JobNativeEvents.emit("onCancelRequested", id)
                    // Record the cancellation natively right away: if Dart
                    // is already dead, reconcile still sees "cancelled"
                    // and will not register a partial output file.
                    JobRecordStore.write(
                        this, id, jobs[id]?.title ?: "عملية",
                        status = "cancelled", message = "تم الإلغاء",
                        outputPath = jobs[id]?.outputPath,
                    )
                    jobs[id]?.stage = "جارٍ الإلغاء…"
                    jobs[id]?.let { refreshNotifications(it.id, force = true) }
                }
            }
            else -> {
                // Restarted by the system with no intent and no jobs: stop.
                if (jobs.isEmpty()) stopSelf()
            }
        }
        return START_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        // stopWithTask=false: keep running. The activity/engine may be
        // destroyed, so tell the user honestly that work continues in the
        // background; JobManager reconciles on next launch if Dart died.
        for (info in jobs.values) {
            info.stage = "العملية مستمرة في الخلفية…"
        }
        refreshAllNotifications(force = true)
        super.onTaskRemoved(rootIntent)
    }

    /**
     * Android 15 (API 35) dataSync foreground-service time limit reached.
     * Compiles against compileSdk >= 35; on older devices the system never
     * calls it. Cancel in Dart, notify, and stop before the system kills us.
     */
    override fun onTimeout(startId: Int) {
        super.onTimeout(startId)
        val active = jobs.values.toList()
        jobs.clear()
        for (info in active) {
            JobRecordStore.write(
                this, info.id, info.title, status = "failed",
                outputPath = info.outputPath,
                message = "توقفت العملية لأنها تجاوزت الحد المسموح للعمل في الخلفية.",
            )
            JobNativeEvents.emit("onCancelRequested", info.id)
            postDoneNotification(
                this,
                info.id,
                info.title,
                success = false,
                message = "توقفت العملية لأنها تجاوزت الحد المسموح للعمل في الخلفية.",
            )
            notificationManager().cancel(progressNotificationId(info.id))
        }
        releaseWakeLock()
        stopForegroundCompat()
        stopSelf()
    }

    override fun onDestroy() {
        for (runnable in trailingUpdates.values) handler.removeCallbacks(runnable)
        trailingUpdates.clear()
        releaseWakeLock()
        if (instance === this) instance = null
        super.onDestroy()
    }

    // ------------------------------------------------------------- jobs

    private fun finishJob(
        id: String,
        title: String?,
        success: Boolean,
        message: String?,
        status: String? = null,
        outputPath: String? = null,
    ) {
        val info = jobs.remove(id)
        JobRecordStore.write(
            this, id, title ?: info?.title ?: "عملية",
            status = status ?: if (success) "completed" else "failed",
            outputPath = outputPath ?: info?.outputPath,
            message = message,
        )
        trailingUpdates.remove(id)?.let { handler.removeCallbacks(it) }
        lastNotifyAt.remove(id)
        notificationManager().cancel(progressNotificationId(id))
        postDoneNotification(
            this,
            id,
            title ?: info?.title ?: "عملية",
            success,
            message,
        )
        if (jobs.isEmpty()) {
            releaseWakeLock()
            stopForegroundCompat()
            stopSelf()
        } else {
            // Promote the next job to the foreground notification.
            refreshAllNotifications(force = true)
        }
    }

    // ----------------------------------------------------- notifications

    private fun notificationManager(): NotificationManager =
        getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private fun progressNotificationId(jobId: String): Int =
        7200 + (jobId.hashCode() and 0x3FF)

    /** Refresh one job's notification, throttled to ≤2/second (trailing). */
    private fun refreshNotifications(jobId: String, force: Boolean = false) {
        val now = System.currentTimeMillis()
        val last = lastNotifyAt[jobId] ?: 0L
        if (!force && now - last < THROTTLE_MS) {
            if (!trailingUpdates.containsKey(jobId)) {
                val runnable = Runnable {
                    trailingUpdates.remove(jobId)
                    refreshNotifications(jobId, force = true)
                }
                trailingUpdates[jobId] = runnable
                handler.postDelayed(runnable, THROTTLE_MS - (now - last))
            }
            return
        }
        lastNotifyAt[jobId] = now
        refreshAllNotifications(force = true)
    }

    private fun refreshAllNotifications(force: Boolean = false) {
        if (jobs.isEmpty()) return
        val primary = jobs.values.first()
        val primaryNotification = buildProgressNotification(primary)
        try {
            if (!foregroundStarted) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    startForeground(
                        FOREGROUND_ID,
                        primaryNotification,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
                    )
                } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    startForeground(
                        FOREGROUND_ID,
                        primaryNotification,
                        ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC,
                    )
                } else {
                    startForeground(FOREGROUND_ID, primaryNotification)
                }
                foregroundStarted = true
            } else {
                notificationManager().notify(FOREGROUND_ID, primaryNotification)
            }
        } catch (e: Exception) {
            // E.g. ForegroundServiceStartNotAllowedException when started
            // from the background on Android 12+: fall back to a plain
            // ongoing notification; processing itself is unaffected.
            try {
                notificationManager().notify(FOREGROUND_ID, primaryNotification)
            } catch (_: Exception) {
            }
        }
        // Additional concurrent jobs get their own progress notifications.
        for (info in jobs.values.drop(1)) {
            try {
                notificationManager().notify(
                    progressNotificationId(info.id),
                    buildProgressNotification(info),
                )
            } catch (_: Exception) {
            }
        }
        // The primary job must not also keep a separate notification.
        notificationManager().cancel(progressNotificationId(primary.id))
    }

    private fun buildProgressNotification(info: JobInfo): Notification {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_PROGRESS)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val percent = if (info.progress >= 0f) {
            (info.progress.coerceIn(0f, 1f) * 100).toInt()
        } else {
            -1
        }
        val text = when {
            info.stage != null && percent >= 0 -> "${info.stage} • $percent٪"
            info.stage != null -> info.stage
            percent >= 0 -> "جارٍ المعالجة… $percent٪"
            else -> "جارٍ المعالجة…"
        }
        builder
            .setSmallIcon(R.drawable.ic_stat_alaa)
            .setContentTitle(info.title)
            .setContentText(text)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setContentIntent(openJobPendingIntent(this, info.id))
            .addAction(
                Notification.Action.Builder(
                    Icon.createWithResource(
                        this,
                        android.R.drawable.ic_menu_close_clear_cancel,
                    ),
                    "إلغاء",
                    cancelPendingIntent(info.id),
                ).build()
            )
        if (percent >= 0) {
            builder.setProgress(100, percent, false)
        } else {
            builder.setProgress(0, 0, true)
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            @Suppress("DEPRECATION")
            builder.setPriority(Notification.PRIORITY_LOW)
        }
        return builder.build()
    }

    private fun cancelPendingIntent(jobId: String): PendingIntent {
        val intent = Intent(this, JobForegroundService::class.java).apply {
            action = ACTION_CANCEL
            data = Uri.parse("alaa://job-cancel/$jobId")
            putExtra(EXTRA_JOB_ID, jobId)
        }
        return PendingIntent.getService(
            this,
            jobId.hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun stopForegroundCompat() {
        if (!foregroundStarted) return
        foregroundStarted = false
        try {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } catch (_: Exception) {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
    }

    // ---------------------------------------------------------- WakeLock

    private fun acquireWakeLock() {
        try {
            if (wakeLock?.isHeld == true) return
            val pm = getSystemService(Context.POWER_SERVICE) as PowerManager
            wakeLock = pm.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "AlaaStudioPro:JobForegroundService",
            ).apply {
                setReferenceCounted(false)
                // Hard backstop (matches the dataSync daily budget); the
                // lock is normally released as soon as the queue empties.
                acquire(WAKELOCK_TIMEOUT_MS)
            }
        } catch (_: Exception) {
            // WAKE_LOCK is declared; failure here must not break the job.
        }
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) wakeLock?.release()
        } catch (_: Exception) {
        } finally {
            wakeLock = null
        }
    }

    companion object {
        const val ACTION_START = "com.alaadev.studiopro.action.JOB_START"
        const val ACTION_UPDATE = "com.alaadev.studiopro.action.JOB_UPDATE"
        const val ACTION_FINISH = "com.alaadev.studiopro.action.JOB_FINISH"
        const val ACTION_CANCEL = "com.alaadev.studiopro.action.JOB_CANCEL"
        const val EXTRA_JOB_ID = "jobId"
        const val EXTRA_TITLE = "title"
        const val EXTRA_STAGE = "stage"
        const val EXTRA_PROGRESS = "progress"
        const val EXTRA_SUCCESS = "success"
        const val EXTRA_MESSAGE = "message"
        const val EXTRA_OPEN_JOB_ID = "openJobId"
        const val EXTRA_TOOL_ID = "toolId"
        const val EXTRA_KIND = "kind"
        const val EXTRA_OUTPUT_KIND = "outputKind"
        const val EXTRA_OUTPUT_PATH = "outputPath"
        const val EXTRA_STARTED_AT_MS = "startedAtMs"
        const val EXTRA_STATUS = "status"

        private const val CHANNEL_PROGRESS = "jobs_progress"
        private const val CHANNEL_DONE = "jobs_done"
        private const val FOREGROUND_ID = 7100
        private const val THROTTLE_MS = 500L // ≤2 updates/second
        private const val WAKELOCK_TIMEOUT_MS = 6L * 60L * 60L * 1000L

        @Volatile
        private var instance: JobForegroundService? = null

        fun createChannels(context: Context) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
            val nm = context.getSystemService(Context.NOTIFICATION_SERVICE)
                as NotificationManager
            nm.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_PROGRESS,
                    "تقدم العمليات",
                    NotificationManager.IMPORTANCE_LOW,
                ).apply {
                    description = "إشعار هادئ يوضح تقدم المعالجة في الخلفية"
                    setShowBadge(false)
                }
            )
            nm.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_DONE,
                    "انتهاء العمليات",
                    NotificationManager.IMPORTANCE_HIGH,
                ).apply {
                    description = "تنبيه عند اكتمال العملية أو فشلها"
                }
            )
        }

        /** Start the service (from foreground) and show progress. */
        fun start(
            context: Context,
            jobId: String,
            title: String,
            stage: String?,
            toolId: String? = null,
            kind: String? = null,
            outputKind: String? = null,
            outputPath: String? = null,
            startedAtMs: Long? = null,
        ): Boolean {
            // Write the record even if starting the service is refused:
            // reconciliation must still find this job after process death.
            JobRecordStore.write(
                context, jobId, title, status = "running",
                toolId = toolId, kind = kind, outputKind = outputKind,
                outputPath = outputPath, startedAtMs = startedAtMs,
            )
            val intent = Intent(context, JobForegroundService::class.java).apply {
                action = ACTION_START
                putExtra(EXTRA_JOB_ID, jobId)
                putExtra(EXTRA_TITLE, title)
                if (stage != null) putExtra(EXTRA_STAGE, stage)
                if (toolId != null) putExtra(EXTRA_TOOL_ID, toolId)
                if (kind != null) putExtra(EXTRA_KIND, kind)
                if (outputKind != null) putExtra(EXTRA_OUTPUT_KIND, outputKind)
                if (outputPath != null) putExtra(EXTRA_OUTPUT_PATH, outputPath)
                if (startedAtMs != null) putExtra(EXTRA_STARTED_AT_MS, startedAtMs)
            }
            return try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
                true
            } catch (_: Exception) {
                false
            }
        }

        fun update(
            context: Context,
            jobId: String,
            progress: Double?,
            stage: String?,
            outputPath: String? = null,
            status: String? = null,
        ): Boolean {
            val svc = instance
            if (svc != null) {
                svc.handler.post {
                    val info = svc.jobs[jobId] ?: return@post
                    info.progress = progress?.toFloat() ?: -1f
                    if (stage != null) info.stage = stage
                    val outputChanged =
                        outputPath != null && outputPath != info.outputPath
                    if (outputPath != null) info.outputPath = outputPath
                    if (status != null || outputChanged) {
                        // e.g. Dart-side cancel while the runner settles:
                        // record "cancelled" now so a process death in
                        // between cannot resurrect a partial output.
                        JobRecordStore.write(
                            svc, jobId, info.title,
                            status = status ?: "running",
                            outputPath = info.outputPath,
                        )
                    }
                    svc.refreshNotifications(jobId)
                }
                return true
            }
            if (outputPath != null || status != null) {
                JobRecordStore.write(
                    context, jobId, null, status = status ?: "running",
                    outputPath = outputPath,
                )
            }
            // Service not running (e.g. process restarted): restart it so
            // the user still sees progress.
            return start(context, jobId, "عملية", stage, outputPath = outputPath)
        }

        fun finish(
            context: Context,
            jobId: String,
            title: String,
            success: Boolean,
            message: String?,
            status: String? = null,
            outputPath: String? = null,
        ): Boolean {
            val svc = instance
            if (svc != null) {
                svc.handler.post {
                    svc.finishJob(jobId, title, success, message, status, outputPath)
                }
                return true
            }
            JobRecordStore.write(
                context, jobId, title,
                status = status ?: if (success) "completed" else "failed",
                outputPath = outputPath, message = message,
            )
            // No service to stop: still tell the user the outcome.
            createChannels(context)
            postDoneNotification(context, jobId, title, success, message)
            return true
        }

        private fun openJobPendingIntent(context: Context, jobId: String): PendingIntent {
            val intent = Intent(context, MainActivity::class.java).apply {
                action = Intent.ACTION_VIEW
                data = Uri.parse("alaa://job/$jobId")
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra(EXTRA_OPEN_JOB_ID, jobId)
            }
            return PendingIntent.getActivity(
                context,
                jobId.hashCode(),
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        private fun postDoneNotification(
            context: Context,
            jobId: String,
            title: String,
            success: Boolean,
            message: String?,
        ) {
            try {
                createChannels(context)
                val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    Notification.Builder(context, CHANNEL_DONE)
                } else {
                    @Suppress("DEPRECATION")
                    Notification.Builder(context)
                }
                val headline = if (success) "اكتملت العملية ✅" else "لم تكتمل العملية"
                val text = when {
                    message != null && message.isNotEmpty() -> "$title • $message"
                    success -> "$title • تم الحفظ في مكتبتي"
                    else -> title
                }
                builder
                    .setSmallIcon(R.drawable.ic_stat_alaa)
                    .setContentTitle(headline)
                    .setContentText(text)
                    .setStyle(Notification.BigTextStyle().bigText(text))
                    .setAutoCancel(true)
                    .setContentIntent(openJobPendingIntent(context, jobId))
                if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
                    @Suppress("DEPRECATION")
                    builder.setPriority(Notification.PRIORITY_HIGH)
                }
                val nm = context.getSystemService(Context.NOTIFICATION_SERVICE)
                    as NotificationManager
                nm.notify(7300 + (jobId.hashCode() and 0x3FF), builder.build())
            } catch (_: Exception) {
                // Notifications are best-effort (permission may be denied).
            }
        }
    }
}
