package com.x1marc.awtrix_ng_remote

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONObject
import java.util.Calendar

/**
 * Zeitpläne aus der App: es gibt immer genau EINEN Alarm für den nächsten
 * fälligen Zeitpunkt. Beim Auslösen werden alle dort fälligen Pläne
 * ausgeführt und der nächste Alarm gestellt.
 */
object Schedules {
    private const val ACTION = "com.x1marc.awtrix.SCHEDULE"
    private const val REQ = 4711

    /** Wochentag 1 = Mo … 7 = So. */
    private fun dow(cal: Calendar): Int =
        ((cal.get(Calendar.DAY_OF_WEEK) + 5) % 7) + 1

    private fun pending(ctx: Context, ids: IntArray?, at: Long): PendingIntent {
        val i = Intent(ctx, ScheduleReceiver::class.java).setAction(ACTION)
        if (ids != null) {
            i.putExtra("ids", ids)
            i.putExtra("at", at)
        }
        return PendingIntent.getBroadcast(
            ctx, REQ, i,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    fun reschedule(ctx: Context) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        am.cancel(pending(ctx, null, 0))
        val list = Awtrix.cfg(ctx).optJSONArray("schedules") ?: return
        val now = System.currentTimeMillis()
        var best = Long.MAX_VALUE
        val ids = ArrayList<Int>()
        for (k in 0 until list.length()) {
            val s = list.optJSONObject(k) ?: continue
            if (!s.optBoolean("enabled", true)) continue
            val days = s.optJSONArray("days") ?: continue
            val set = HashSet<Int>()
            for (j in 0 until days.length()) set.add(days.optInt(j))
            for (off in 0..7) {
                val c = Calendar.getInstance()
                c.add(Calendar.DAY_OF_YEAR, off)
                c.set(Calendar.HOUR_OF_DAY, s.optInt("h"))
                c.set(Calendar.MINUTE, s.optInt("m"))
                c.set(Calendar.SECOND, 0)
                c.set(Calendar.MILLISECOND, 0)
                val t = c.timeInMillis
                if (t <= now + 1000 || dow(c) !in set) continue
                if (t < best) {
                    best = t
                    ids.clear()
                }
                if (t == best) ids.add(s.optInt("id"))
                break
            }
        }
        if (best == Long.MAX_VALUE) return
        val pi = pending(ctx, ids.toIntArray(), best)
        try {
            if (Build.VERSION.SDK_INT >= 31 && !am.canScheduleExactAlarms()) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, best, pi)
            } else if (Build.VERSION.SDK_INT >= 23) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, best, pi)
            } else {
                am.setExact(AlarmManager.RTC_WAKEUP, best, pi)
            }
        } catch (_: SecurityException) {
            if (Build.VERSION.SDK_INT >= 23) {
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, best, pi)
            } else {
                am.set(AlarmManager.RTC_WAKEUP, best, pi)
            }
        }
    }

    fun run(ctx: Context, s: JSONObject) {
        val c = Awtrix.cfg(ctx)
        val devs = Awtrix.targets(c, s.optString("target", "all"))
        when (s.optString("action")) {
            "power_on" -> Awtrix.forAll(devs) { Awtrix.power(it, true) }
            "power_off" -> Awtrix.forAll(devs) { Awtrix.power(it, false) }
            "brightness" -> Awtrix.forAll(devs) { Awtrix.brightness(it, s.optInt("value", 120)) }
            "text" -> Awtrix.forAll(devs) { Awtrix.text(it, s.optString("value")) }
            "moodlight" -> Awtrix.forAll(devs) { Awtrix.moodlight(it, s.optString("value")) }
            "moodlight_off" -> Awtrix.forAll(devs) { Awtrix.moodlightOff(it) }
            "next_app" -> Awtrix.forAll(devs) { Awtrix.nextApp(it) }
            "favorite" -> {
                val f = Awtrix.favorite(c, s.optInt("value", 0))
                if (f != null) Awtrix.forAll(devs) { d ->
                    Awtrix.notify(d, f.optJSONObject("body")
                        ?: JSONObject().put("text", f.optString("name")))
                }
            }
        }
    }

    fun fire(ctx: Context, ids: IntArray) {
        val list = Awtrix.cfg(ctx).optJSONArray("schedules") ?: return
        for (k in 0 until list.length()) {
            val s = list.optJSONObject(k) ?: continue
            if (s.optInt("id") in ids && s.optBoolean("enabled", true)) {
                try { run(ctx, s) } catch (_: Exception) {}
            }
        }
    }
}

/** Empfängt Zeitplan-Alarme sowie Neustart/Zeitänderung (-> neu planen). */
class ScheduleReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        val pending = goAsync()
        Awtrix.bg {
            try {
                val ids = intent.getIntArrayExtra("ids")
                if (ids != null && ids.isNotEmpty()) {
                    // Nur ausführen, wenn der Alarm nicht viel zu spät kommt.
                    val at = intent.getLongExtra("at", 0)
                    if (at == 0L || System.currentTimeMillis() - at < 30 * 60 * 1000) {
                        Schedules.fire(ctx, ids)
                    }
                }
                Schedules.reschedule(ctx)
                if (ids == null) Health.reschedule(ctx) // Neustart/Zeitänderung
            } finally {
                pending.finish()
            }
        }
    }
}
