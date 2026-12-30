package com.maplekaedee.recalldeck

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class ReminderBroadcastReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val slotIndex = intent.getIntExtra(ReminderScheduler.EXTRA_SLOT_INDEX, -1)
        val hourUtc7 = intent.getIntExtra(ReminderScheduler.EXTRA_HOUR_UTC7, -1)
        if (slotIndex !in ReminderScheduler.REMINDER_HOURS_UTC7.indices || hourUtc7 < 0) {
            return
        }

        if (!ReminderScheduler.isRemindersEnabled(context) ||
            !ReminderScheduler.hasNotificationPermission(context)
        ) {
            ReminderScheduler.cancelAllReminders(context)
            return
        }

        val prefs = context.getSharedPreferences(
            ReminderScheduler.PREFS_NAME,
            Context.MODE_PRIVATE,
        )
        val lastStudiedDay = prefs.getString(
            ReminderScheduler.KEY_LAST_STUDIED_DAY_UTC7,
            null,
        )
        val savedStreakDays = prefs.getInt(ReminderScheduler.KEY_SAVED_STREAK_DAYS, 0)
        val dueCardsCount = prefs.getInt(ReminderScheduler.KEY_DUE_CARDS_COUNT, 0)

        val todayIso = ReminderScheduler.todayIsoUtc7()
        if (lastStudiedDay != todayIso) {
            val effectiveStreak = if (lastStudiedDay == ReminderScheduler.yesterdayIsoUtc7()) {
                savedStreakDays
            } else {
                0
            }
            val (title, body) = ReminderScheduler.buildReminderCopy(
                hourUtc7 = hourUtc7,
                effectiveStreakDays = effectiveStreak,
                dueCardsCount = dueCardsCount,
            )
            ReminderScheduler.showHeadsUpNotification(
                context = context,
                id = ReminderScheduler.BASE_NOTIFICATION_ID + slotIndex,
                title = title,
                body = body,
            )
        }

        ReminderScheduler.scheduleSingleSlotForTomorrow(
            context = context,
            slotIndex = slotIndex,
            hourUtc7 = hourUtc7,
        )
    }
}
