package com.maplekaedee.recalldeck

import android.Manifest
import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import java.util.Calendar
import java.util.Locale
import java.util.TimeZone

object ReminderScheduler {
    const val PREFS_NAME = "recalldeck_prefs"
    const val KEY_NOTIFICATION_PERMISSION_REQUESTED = "notification_permission_requested"
    const val KEY_REMINDERS_ENABLED = "reminders_enabled"
    const val KEY_LAST_STUDIED_DAY_UTC7 = "last_studied_day_utc7"
    const val KEY_SAVED_STREAK_DAYS = "saved_streak_days"
    const val KEY_DUE_CARDS_COUNT = "due_cards_count"

    const val REMINDER_CHANNEL_ID = "recalldeck_study_reminders"
    const val REMINDER_CHANNEL_NAME = "Study & Streak Reminders"
    const val DEFAULT_NOTIFICATION_ID = 1001
    const val BASE_NOTIFICATION_ID = 2001

    const val EXTRA_SLOT_INDEX = "slot_index"
    const val EXTRA_HOUR_UTC7 = "hour_utc7"

    val REMINDER_HOURS_UTC7 = intArrayOf(8, 13, 16, 19, 22)
    private const val STREAK_REMINDER_HOUR_UTC7 = 22
    private val UTC_PLUS_7: TimeZone = TimeZone.getTimeZone("GMT+07:00")

    fun hasNotificationPermission(context: Context): Boolean {
        val enabled = NotificationManagerCompat.from(context).areNotificationsEnabled()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val runtimeGranted = ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
            return runtimeGranted && enabled
        }
        return enabled
    }

    fun ensureReminderChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return
        }
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        if (manager.getNotificationChannel(REMINDER_CHANNEL_ID) != null) {
            return
        }
        val channel = NotificationChannel(
            REMINDER_CHANNEL_ID,
            REMINDER_CHANNEL_NAME,
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Heads-up study reminders and daily streak alerts (UTC+7)"
            enableVibration(true)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        manager.createNotificationChannel(channel)
    }

    fun showHeadsUpNotification(
        context: Context,
        id: Int,
        title: String,
        body: String,
    ): String {
        if (!hasNotificationPermission(context)) {
            return "permission_denied"
        }
        ensureReminderChannel(context)
        val launchIntent = Intent(context, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val pendingIntentFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val contentIntent = PendingIntent.getActivity(
            context,
            id,
            launchIntent,
            pendingIntentFlags,
        )
        val notification = NotificationCompat.Builder(context, REMINDER_CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_recalldeck)
            .setColor(0xFF1E50A2.toInt())
            .setContentTitle(if (title.isNotBlank()) title else "RecallDeck")
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(NotificationCompat.DEFAULT_ALL)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setAutoCancel(true)
            .setContentIntent(contentIntent)
            .build()
        return postNotification(context, id, notification)
    }

    @SuppressLint("MissingPermission")
    private fun postNotification(
        context: Context,
        id: Int,
        notification: Notification,
    ): String {
        return try {
            NotificationManagerCompat.from(context).notify(id, notification)
            "shown"
        } catch (_: SecurityException) {
            "permission_denied"
        }
    }

    fun isRemindersEnabled(context: Context): Boolean {
        return context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getBoolean(KEY_REMINDERS_ENABLED, true)
    }

    fun setRemindersEnabled(context: Context, enabled: Boolean) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putBoolean(KEY_REMINDERS_ENABLED, enabled)
            .apply()
        if (!enabled) {
            cancelAllReminders(context)
        }
    }

    fun todayIsoUtc7(nowMillis: Long = System.currentTimeMillis()): String {
        val cal = Calendar.getInstance(UTC_PLUS_7).apply { timeInMillis = nowMillis }
        return formatCalendarIso(cal)
    }

    fun yesterdayIsoUtc7(nowMillis: Long = System.currentTimeMillis()): String {
        val cal = Calendar.getInstance(UTC_PLUS_7).apply {
            timeInMillis = nowMillis
            add(Calendar.DAY_OF_YEAR, -1)
        }
        return formatCalendarIso(cal)
    }

    private fun formatCalendarIso(cal: Calendar): String {
        return String.format(
            Locale.US,
            "%04d-%02d-%02d",
            cal.get(Calendar.YEAR),
            cal.get(Calendar.MONTH) + 1,
            cal.get(Calendar.DAY_OF_MONTH),
        )
    }

    fun nextTriggerMillisUtc7(
        hourUtc7: Int,
        skipToday: Boolean,
        nowMillis: Long = System.currentTimeMillis(),
    ): Long {
        val cal = Calendar.getInstance(UTC_PLUS_7).apply {
            timeInMillis = nowMillis
            set(Calendar.HOUR_OF_DAY, hourUtc7)
            set(Calendar.MINUTE, 0)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
            if (skipToday || timeInMillis <= nowMillis) {
                add(Calendar.DAY_OF_YEAR, 1)
            }
        }
        return cal.timeInMillis
    }

    fun syncSchedule(
        context: Context,
        studiedToday: Boolean,
        currentStreakDays: Int,
        dueCardsCount: Int,
        lastStudiedDayUtc7: String?,
    ): Int {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit()
            .putInt(KEY_SAVED_STREAK_DAYS, currentStreakDays.coerceAtLeast(0))
            .putInt(KEY_DUE_CARDS_COUNT, dueCardsCount.coerceAtLeast(0))
            .apply {
                if (!lastStudiedDayUtc7.isNullOrBlank()) {
                    putString(KEY_LAST_STUDIED_DAY_UTC7, lastStudiedDayUtc7)
                } else {
                    remove(KEY_LAST_STUDIED_DAY_UTC7)
                }
            }
            .apply()

        if (!isRemindersEnabled(context) || !hasNotificationPermission(context)) {
            cancelAllReminders(context)
            return 0
        }

        ensureReminderChannel(context)
        val nowMillis = System.currentTimeMillis()
        var scheduled = 0
        for (slotIndex in REMINDER_HOURS_UTC7.indices) {
            val hourUtc7 = REMINDER_HOURS_UTC7[slotIndex]
            val triggerAtMs = nextTriggerMillisUtc7(
                hourUtc7 = hourUtc7,
                skipToday = studiedToday,
                nowMillis = nowMillis,
            )
            scheduleAlarm(context, slotIndex, hourUtc7, triggerAtMs)
            scheduled++
        }
        return scheduled
    }

    fun rescheduleFromPrefs(context: Context): Int {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val savedDay = prefs.getString(KEY_LAST_STUDIED_DAY_UTC7, null)
        val savedStreak = prefs.getInt(KEY_SAVED_STREAK_DAYS, 0)
        val dueCards = prefs.getInt(KEY_DUE_CARDS_COUNT, 0)
        val todayIso = todayIsoUtc7()
        val studiedToday = savedDay == todayIso
        return syncSchedule(
            context = context,
            studiedToday = studiedToday,
            currentStreakDays = savedStreak,
            dueCardsCount = dueCards,
            lastStudiedDayUtc7 = savedDay,
        )
    }

    fun scheduleSingleSlotForTomorrow(
        context: Context,
        slotIndex: Int,
        hourUtc7: Int,
    ) {
        if (!isRemindersEnabled(context) || !hasNotificationPermission(context)) {
            return
        }
        if (slotIndex !in REMINDER_HOURS_UTC7.indices) {
            return
        }
        val triggerAtMs = nextTriggerMillisUtc7(
            hourUtc7 = hourUtc7,
            skipToday = true,
        )
        scheduleAlarm(context, slotIndex, hourUtc7, triggerAtMs)
    }

    fun cancelAllReminders(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        for (slotIndex in REMINDER_HOURS_UTC7.indices) {
            val pendingIntent = buildAlarmPendingIntent(
                context = context,
                slotIndex = slotIndex,
                hourUtc7 = REMINDER_HOURS_UTC7[slotIndex],
                noCreate = true,
            ) ?: continue
            alarmManager.cancel(pendingIntent)
            pendingIntent.cancel()
        }
    }

    private fun scheduleAlarm(
        context: Context,
        slotIndex: Int,
        hourUtc7: Int,
        triggerAtMs: Long,
    ) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val pendingIntent = buildAlarmPendingIntent(
            context = context,
            slotIndex = slotIndex,
            hourUtc7 = hourUtc7,
            noCreate = false,
        ) ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            alarmManager.setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                triggerAtMs,
                pendingIntent,
            )
        } else {
            alarmManager.set(
                AlarmManager.RTC_WAKEUP,
                triggerAtMs,
                pendingIntent,
            )
        }
    }

    private fun buildAlarmPendingIntent(
        context: Context,
        slotIndex: Int,
        hourUtc7: Int,
        noCreate: Boolean,
    ): PendingIntent? {
        val intent = Intent(context, ReminderBroadcastReceiver::class.java).apply {
            action = "com.maplekaedee.recalldeck.ACTION_STUDY_REMINDER_$hourUtc7"
            putExtra(EXTRA_SLOT_INDEX, slotIndex)
            putExtra(EXTRA_HOUR_UTC7, hourUtc7)
        }
        var flags = if (noCreate) {
            PendingIntent.FLAG_NO_CREATE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            flags = flags or PendingIntent.FLAG_IMMUTABLE
        }
        return PendingIntent.getBroadcast(
            context,
            BASE_NOTIFICATION_ID + slotIndex,
            intent,
            flags,
        )
    }

    fun buildReminderCopy(
        hourUtc7: Int,
        effectiveStreakDays: Int,
        dueCardsCount: Int,
    ): Pair<String, String> {
        val cardLabel = if (dueCardsCount == 1) "1 card" else "$dueCardsCount cards"
        return when (hourUtc7) {
            8 -> "Morning review" to if (dueCardsCount > 0) {
                "Start your day with $cardLabel due in RecallDeck."
            } else {
                "Take a quick Japanese review to start your day."
            }

            13 -> "Midday check-in" to if (dueCardsCount > 0) {
                "You still have $cardLabel due today."
            } else {
                "Ready for a short Japanese study session?"
            }

            16 -> "Afternoon study" to if (dueCardsCount > 0) {
                "Keep your momentum going — $cardLabel waiting."
            } else {
                "A quick flashcard session keeps words fresh."
            }

            19 -> "Evening review" to if (dueCardsCount > 0) {
                "Wind down with your $cardLabel remaining for today."
            } else {
                "Make time for a quick evening review."
            }

            STREAK_REMINDER_HOUR_UTC7 -> if (effectiveStreakDays > 0) {
                "Save your $effectiveStreakDays-day streak!" to
                    "2 hours left before 00:00 UTC+7 reset. Study at least 1 card now to keep your streak alive!"
            } else {
                "Last chance to study today" to
                    "2 hours left before 00:00 UTC+7 reset. Study 1 card before midnight to start a streak!"
            }

            else -> "Time to study" to if (dueCardsCount > 0) {
                "$cardLabel due today in RecallDeck."
            } else {
                "Open RecallDeck for your daily review."
            }
        }
    }
}
