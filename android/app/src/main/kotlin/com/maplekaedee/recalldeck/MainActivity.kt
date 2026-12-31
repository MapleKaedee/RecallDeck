package com.maplekaedee.recalldeck

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var pendingNotificationPermissionResult: MethodChannel.Result? = null
    private var pendingMicrophonePermissionResult: MethodChannel.Result? = null
    private var audioController: AudioRecorderPlayer? = null
    private var audioMethodChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            UPDATER_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getAppVersion" -> {
                    val info = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        packageManager.getPackageInfo(
                            packageName,
                            PackageManager.PackageInfoFlags.of(0),
                        )
                    } else {
                        @Suppress("DEPRECATION")
                        packageManager.getPackageInfo(packageName, 0)
                    }
                    val versionCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        info.longVersionCode
                    } else {
                        @Suppress("DEPRECATION")
                        info.versionCode.toLong()
                    }
                    result.success(
                        mapOf(
                            "versionName" to (info.versionName ?: "0.0.0"),
                            "versionCode" to versionCode.toInt(),
                        ),
                    )
                }

                "getUpdateCacheDir" -> {
                    val dir = File(cacheDir, "updates").apply { mkdirs() }
                    result.success(dir.absolutePath)
                }

                "canRequestPackageInstalls" -> {
                    val allowed = Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                        packageManager.canRequestPackageInstalls()
                    result.success(allowed)
                }

                "openUnknownSourcesSettings" -> {
                    try {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                Uri.parse("package:$packageName"),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SETTINGS_ERROR", e.message, null)
                    }
                }

                "installApk" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.error("INVALID_PATH", "APK path is required.", null)
                        return@setMethodCallHandler
                    }
                    val file = File(path)
                    if (!file.exists()) {
                        result.error("FILE_NOT_FOUND", "APK file not found.", null)
                        return@setMethodCallHandler
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                        !packageManager.canRequestPackageInstalls()
                    ) {
                        result.success("needs_permission")
                        return@setMethodCallHandler
                    }
                    try {
                        val uri = FileProvider.getUriForFile(
                            this,
                            "$packageName.update_fileprovider",
                            file,
                        )
                        val intent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, "application/vnd.android.package-archive")
                            addFlags(
                                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                    Intent.FLAG_ACTIVITY_NEW_TASK,
                            )
                        }
                        startActivity(intent)
                        result.success("launched")
                    } catch (e: Exception) {
                        result.error("INSTALL_ERROR", e.message, null)
                    }
                }

                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            NOTIFICATIONS_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getPermissionStatus" -> {
                    result.success(getNotificationPermissionStatus())
                }

                "requestPermission" -> {
                    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                        result.success(getNotificationPermissionStatus())
                        return@setMethodCallHandler
                    }
                    if (ReminderScheduler.hasNotificationPermission(this)) {
                        result.success("granted")
                        return@setMethodCallHandler
                    }
                    if (pendingNotificationPermissionResult != null) {
                        result.error(
                            "IN_PROGRESS",
                            "A notification permission request is already in progress.",
                            null,
                        )
                        return@setMethodCallHandler
                    }
                    getSharedPreferences(ReminderScheduler.PREFS_NAME, Context.MODE_PRIVATE)
                        .edit()
                        .putBoolean(ReminderScheduler.KEY_NOTIFICATION_PERMISSION_REQUESTED, true)
                        .apply()
                    pendingNotificationPermissionResult = result
                    ActivityCompat.requestPermissions(
                        this,
                        arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                        NOTIFICATION_PERMISSION_REQUEST_CODE,
                    )
                }

                "openNotificationSettings" -> {
                    try {
                        ReminderScheduler.ensureReminderChannel(this)
                        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            }
                        } else {
                            Intent("android.settings.APP_NOTIFICATION_SETTINGS").apply {
                                putExtra("app_package", packageName)
                                putExtra("app_uid", applicationInfo.uid)
                            }
                        }.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        try {
                            startActivity(intent)
                        } catch (_: ActivityNotFoundException) {
                            val fallback = Intent(
                                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                Uri.parse("package:$packageName"),
                            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(fallback)
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SETTINGS_ERROR", e.message, null)
                    }
                }

                "showNotification" -> {
                    val id = call.argument<Int>("id") ?: ReminderScheduler.DEFAULT_NOTIFICATION_ID
                    val title = call.argument<String>("title")?.trim().orEmpty()
                    val body = call.argument<String>("body")?.trim().orEmpty()
                    if (title.isEmpty() && body.isEmpty()) {
                        result.error(
                            "INVALID_NOTIFICATION",
                            "Notification title or body is required.",
                            null,
                        )
                        return@setMethodCallHandler
                    }
                    result.success(
                        ReminderScheduler.showHeadsUpNotification(
                            context = this,
                            id = id,
                            title = title,
                            body = body,
                        ),
                    )
                }

                "getRemindersEnabled" -> {
                    result.success(ReminderScheduler.isRemindersEnabled(this))
                }

                "setRemindersEnabled" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: true
                    ReminderScheduler.setRemindersEnabled(this, enabled)
                    result.success(true)
                }

                "syncReminderSchedule" -> {
                    val studiedToday = call.argument<Boolean>("studiedToday") ?: false
                    val currentStreakDays = call.argument<Int>("currentStreakDays") ?: 0
                    val dueCardsCount = call.argument<Int>("dueCardsCount") ?: 0
                    val lastStudiedDayUtc7 = call.argument<String>("lastStudiedDayUtc7")
                    val scheduled = ReminderScheduler.syncSchedule(
                        context = this,
                        studiedToday = studiedToday,
                        currentStreakDays = currentStreakDays,
                        dueCardsCount = dueCardsCount,
                        lastStudiedDayUtc7 = lastStudiedDayUtc7,
                    )
                    result.success(scheduled)
                }

                "cancelDailyReminders" -> {
                    ReminderScheduler.cancelAllReminders(this)
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }

        val controller = audioController ?: AudioRecorderPlayer(applicationContext).also {
            audioController = it
        }
        val audioChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AUDIO_CHANNEL,
        )
        audioMethodChannel = audioChannel
        audioChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getMicrophonePermissionStatus" -> {
                    result.success(getMicrophonePermissionStatus())
                }

                "requestMicrophonePermission" -> {
                    if (controller.hasMicrophonePermission()) {
                        result.success("granted")
                        return@setMethodCallHandler
                    }
                    if (pendingMicrophonePermissionResult != null) {
                        result.error(
                            "IN_PROGRESS",
                            "A microphone permission request is already in progress.",
                            null,
                        )
                        return@setMethodCallHandler
                    }
                    getSharedPreferences(ReminderScheduler.PREFS_NAME, Context.MODE_PRIVATE)
                        .edit()
                        .putBoolean(KEY_MICROPHONE_PERMISSION_REQUESTED, true)
                        .apply()
                    pendingMicrophonePermissionResult = result
                    ActivityCompat.requestPermissions(
                        this,
                        arrayOf(Manifest.permission.RECORD_AUDIO),
                        MICROPHONE_PERMISSION_REQUEST_CODE,
                    )
                }

                "openAppSettings" -> {
                    try {
                        val intent = Intent(
                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                            Uri.parse("package:$packageName"),
                        ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SETTINGS_ERROR", e.message, null)
                    }
                }

                "startRecording" -> {
                    val temporary = call.argument<Boolean>("temporary") ?: false
                    val (status, path) = controller.startRecording(temporary)
                    result.success(
                        mapOf(
                            "status" to status,
                            "path" to path,
                        ),
                    )
                }

                "stopRecording" -> {
                    result.success(controller.stopRecording())
                }

                "startPlayback" -> {
                    val path = call.argument<String>("path")?.trim().orEmpty()
                    if (path.isEmpty()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    val started = controller.startPlayback(path) { finishedPath ->
                        runOnUiThread {
                            audioMethodChannel?.invokeMethod(
                                "onPlaybackCompleted",
                                mapOf("path" to finishedPath),
                            )
                        }
                    }
                    result.success(started)
                }

                "stopPlayback" -> {
                    controller.stopPlayback()
                    result.success(true)
                }

                "deleteAudioFile" -> {
                    val path = call.argument<String>("path")?.trim().orEmpty()
                    result.success(controller.deleteAudioFile(path))
                }

                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        audioController?.release()
        audioMethodChannel?.setMethodCallHandler(null)
        audioMethodChannel = null
        super.onDestroy()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (requestCode == NOTIFICATION_PERMISSION_REQUEST_CODE) {
            val pending = pendingNotificationPermissionResult
            pendingNotificationPermissionResult = null
            if (pending != null) {
                val granted = grantResults.isNotEmpty() &&
                    grantResults[0] == PackageManager.PERMISSION_GRANTED
                val status = when {
                    granted -> "granted"
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                        ActivityCompat.shouldShowRequestPermissionRationale(
                            this,
                            Manifest.permission.POST_NOTIFICATIONS,
                        ) -> "denied"
                    else -> "permanently_denied"
                }
                pending.success(status)
            }
            return
        }
        if (requestCode == MICROPHONE_PERMISSION_REQUEST_CODE) {
            val pending = pendingMicrophonePermissionResult
            pendingMicrophonePermissionResult = null
            if (pending != null) {
                val granted = grantResults.isNotEmpty() &&
                    grantResults[0] == PackageManager.PERMISSION_GRANTED
                val status = when {
                    granted -> "granted"
                    ActivityCompat.shouldShowRequestPermissionRationale(
                        this,
                        Manifest.permission.RECORD_AUDIO,
                    ) -> "denied"
                    else -> "permanently_denied"
                }
                pending.success(status)
            }
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    private fun getNotificationPermissionStatus(): String {
        val enabled = NotificationManagerCompat.from(this).areNotificationsEnabled()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            return if (enabled) "granted" else "permanently_denied"
        }
        val runtimeGranted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.POST_NOTIFICATIONS,
        ) == PackageManager.PERMISSION_GRANTED
        if (runtimeGranted && enabled) {
            return "granted"
        }
        if (runtimeGranted && !enabled) {
            return "permanently_denied"
        }
        if (ActivityCompat.shouldShowRequestPermissionRationale(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            )
        ) {
            return "denied"
        }
        val alreadyRequested = getSharedPreferences(
            ReminderScheduler.PREFS_NAME,
            Context.MODE_PRIVATE,
        ).getBoolean(ReminderScheduler.KEY_NOTIFICATION_PERMISSION_REQUESTED, false)
        return if (alreadyRequested) "permanently_denied" else "not_determined"
    }

    private fun getMicrophonePermissionStatus(): String {
        val granted = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED
        if (granted) {
            return "granted"
        }
        if (ActivityCompat.shouldShowRequestPermissionRationale(
                this,
                Manifest.permission.RECORD_AUDIO,
            )
        ) {
            return "denied"
        }
        val alreadyRequested = getSharedPreferences(
            ReminderScheduler.PREFS_NAME,
            Context.MODE_PRIVATE,
        ).getBoolean(KEY_MICROPHONE_PERMISSION_REQUESTED, false)
        return if (alreadyRequested) "permanently_denied" else "not_determined"
    }

    companion object {
        private const val UPDATER_CHANNEL = "com.maplekaedee.recalldeck/updater"
        private const val NOTIFICATIONS_CHANNEL = "com.maplekaedee.recalldeck/notifications"
        private const val AUDIO_CHANNEL = "com.maplekaedee.recalldeck/audio"
        private const val NOTIFICATION_PERMISSION_REQUEST_CODE = 4001
        private const val MICROPHONE_PERMISSION_REQUEST_CODE = 4002
        private const val KEY_MICROPHONE_PERMISSION_REQUESTED = "microphone_permission_requested"
    }
}
