package com.arnobrazz.thalcare_flutter

import android.app.AlarmManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PowerManager
import android.util.Log
import androidx.annotation.Keep
import com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver
import org.json.JSONArray
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import java.util.concurrent.Executors

/**
 * Reschedules persisted medicine/transfusion alarms on reboot, package replace,
 * time/timezone updates, and exact-alarm permission changes while holding a
 * brief partial wake lock and avoiding Gson reflection or cache loss on API 31+.
 */
@Keep
class NotificationRescheduleReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (!SUPPORTED_ACTIONS.contains(action)) return

        val appContext = context.applicationContext
        val pendingResult = goAsync()
        val wakeLock = acquireWakeLock(appContext)
        executor.execute {
            try {
                handleReschedule(appContext, action)
            } catch (error: Exception) {
                Log.e(TAG, "Reschedule failed for action=$action", error)
            } finally {
                releaseWakeLock(wakeLock)
                pendingResult.finish()
            }
        }
    }

    private fun handleReschedule(context: Context, action: String) {
        val flutterPrefs = context.getSharedPreferences(FLUTTER_PREFS, Context.MODE_PRIVATE)
        val backupPrefs = context.getSharedPreferences(BACKUP_PREFS, Context.MODE_PRIVATE)
        val hasMirrorFlag = flutterPrefs.contains(REMINDERS_ACTIVE_KEY)
        val remindersActive = !hasMirrorFlag || flutterPrefs.getBoolean(REMINDERS_ACTIVE_KEY, false)

        if (!remindersActive) {
            backupPrefs.edit().remove(BACKUP_KEY).apply()
            return
        }

        val pluginPrefs = context.getSharedPreferences(PLUGIN_PREFS, Context.MODE_PRIVATE)
        var rawJson = pluginPrefs.getString(PLUGIN_KEY, null)
        if (rawJson.isNullOrBlank() || rawJson == "[]") {
            val backupJson = backupPrefs.getString(BACKUP_KEY, null)
            if (backupJson.isNullOrBlank() || backupJson == "[]") {
                return
            }
            rawJson = backupJson
        }

        val sourceArray = JSONArray(rawJson)
        if (sourceArray.length() == 0) return

        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
        val canScheduleExact =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                alarmManager?.canScheduleExactAlarms() == true
            } else {
                true
            }
        val targetMode = if (canScheduleExact) "alarmClock" else "inexactAllowWhileIdle"

        val normalizedArray = JSONArray()
        for (i in 0 until sourceArray.length()) {
            val item = sourceArray.optJSONObject(i) ?: continue
            item.put("scheduleMode", targetMode)

            val scheduledDateTime = item.optString("scheduledDateTime", "")
            val timeZoneName = item.optString("timeZoneName", DEFAULT_TIME_ZONE)
            val matchComponents = item.optString("matchDateTimeComponents", "")

            if (scheduledDateTime.isNotEmpty()) {
                val zoneId = runCatching { ZoneId.of(timeZoneName) }
                    .getOrElse { ZoneId.of(DEFAULT_TIME_ZONE) }
                val now = ZonedDateTime.now(zoneId)
                val parsed = runCatching { LocalDateTime.parse(scheduledDateTime) }.getOrNull()
                if (parsed != null) {
                    var zdt = ZonedDateTime.of(parsed, zoneId)
                    when (matchComponents) {
                        "Time" -> {
                            if (zdt.isBefore(now.minusMinutes(60))) {
                                while (zdt.isBefore(now)) {
                                    zdt = zdt.plusDays(1)
                                }
                                item.put(
                                    "scheduledDateTime",
                                    DateTimeFormatter.ISO_LOCAL_DATE_TIME.format(zdt.toLocalDateTime()),
                                )
                            }
                        }
                        "DayOfWeekAndTime" -> {
                            if (zdt.isBefore(now.minusMinutes(60))) {
                                val targetDay = zdt.dayOfWeek
                                while (zdt.isBefore(now) || zdt.dayOfWeek != targetDay) {
                                    zdt = zdt.plusDays(1)
                                }
                                item.put(
                                    "scheduledDateTime",
                                    DateTimeFormatter.ISO_LOCAL_DATE_TIME.format(zdt.toLocalDateTime()),
                                )
                            }
                        }
                        "" -> {
                            // Prune stale past one-shot reminders (>2h old) so booting days later
                            // does not fire a burst of expired notifications at once.
                            if (zdt.isBefore(now.minusHours(2))) {
                                continue
                            }
                        }
                    }
                }
            }
            normalizedArray.put(item)
        }

        val normalizedJson = normalizedArray.toString()
        pluginPrefs.edit().putString(PLUGIN_KEY, normalizedJson).commit()
        backupPrefs.edit().putString(BACKUP_KEY, normalizedJson).commit()

        if (normalizedArray.length() > 0) {
            ScheduledNotificationBootReceiver().onReceive(
                context,
                Intent(Intent.ACTION_BOOT_COMPLETED),
            )
            Log.i(
                TAG,
                "Rescheduled ${normalizedArray.length()} reminders (action=$action, mode=$targetMode)",
            )
        }
    }

    private fun acquireWakeLock(context: Context): PowerManager.WakeLock? {
        return try {
            val powerManager = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
            powerManager?.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, WAKE_LOCK_TAG)?.apply {
                setReferenceCounted(false)
                acquire(WAKE_LOCK_TIMEOUT_MS)
            }
        } catch (error: Exception) {
            Log.w(TAG, "Failed to acquire wake lock", error)
            null
        }
    }

    private fun releaseWakeLock(wakeLock: PowerManager.WakeLock?) {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock.release()
            }
        } catch (_: Exception) {
        }
    }

    companion object {
        private const val TAG = "ThalCareNotifReceiver"
        private const val WAKE_LOCK_TAG = "ThalCarePlus:NotifReschedule"
        private const val WAKE_LOCK_TIMEOUT_MS = 10_000L
        private const val PLUGIN_PREFS = "scheduled_notifications"
        private const val PLUGIN_KEY = "scheduled_notifications"
        private const val BACKUP_PREFS = "thalcare_notification_resilience"
        private const val BACKUP_KEY = "thalcare_scheduled_notifications_backup"
        private const val FLUTTER_PREFS = "FlutterSharedPreferences"
        private const val REMINDERS_ACTIVE_KEY = "flutter.thalcare_reminders_active_mirror"
        private const val DEFAULT_TIME_ZONE = "Asia/Dhaka"
        private const val ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED =
            "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED"
        private const val ACTION_QUICKBOOT_POWERON = "android.intent.action.QUICKBOOT_POWERON"
        private const val ACTION_HTC_QUICKBOOT_POWERON = "com.htc.intent.action.QUICKBOOT_POWERON"

        private val SUPPORTED_ACTIONS = setOf(
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            ACTION_QUICKBOOT_POWERON,
            ACTION_HTC_QUICKBOOT_POWERON,
            ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED,
        )

        private val executor = Executors.newSingleThreadExecutor()
    }
}
