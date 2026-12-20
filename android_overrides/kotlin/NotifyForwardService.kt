package com.x1marc.awtrix_ng_remote

import android.app.Notification
import android.content.pm.PackageManager
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONObject

/** Leitet Benachrichtigungen ausgewählter Apps an die Uhr weiter. */
class NotifyForwardService : NotificationListenerService() {

    private val recent = LinkedHashMap<String, Long>()

    private fun appLabel(pkg: String): String = try {
        val pm = packageManager
        pm.getApplicationLabel(pm.getApplicationInfo(pkg, 0)).toString()
    } catch (_: PackageManager.NameNotFoundException) {
        pkg
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        if (sbn == null) return
        val pkg = sbn.packageName ?: return
        if (pkg == packageName) return
        val c = Awtrix.cfg(this)
        val fw = c.optJSONObject("forward") ?: return
        if (!fw.optBoolean("enabled", false)) return
        val apps = fw.optJSONArray("apps") ?: return
        var allowed = false
        for (i in 0 until apps.length()) if (apps.optString(i) == pkg) allowed = true
        if (!allowed) return

        val n = sbn.notification ?: return
        if (n.flags and Notification.FLAG_GROUP_SUMMARY != 0) return
        // Laufende Vorgänge (Musik, Downloads …) nicht weiterleiten – außer Anrufe.
        if (sbn.isOngoing && n.category != Notification.CATEGORY_CALL) return

        val ex = n.extras
        val title = ex?.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim() ?: ""
        val body = (ex?.getCharSequence(Notification.EXTRA_BIG_TEXT)
            ?: ex?.getCharSequence(Notification.EXTRA_TEXT))?.toString()?.trim() ?: ""
        if (title.isEmpty() && body.isEmpty()) return

        val parts = ArrayList<String>()
        if (fw.optBoolean("showApp", true)) parts.add(appLabel(pkg))
        if (title.isNotEmpty()) parts.add(title)
        if (fw.optBoolean("showText", true) && body.isNotEmpty()) parts.add(body)
        val text = parts.joinToString(": ").replace(Regex("\\s+"), " ").take(200)

        // Doppelte (Updates derselben Benachrichtigung) innerhalb 15 s auslassen.
        val now = System.currentTimeMillis()
        val key = "$pkg|$text"
        synchronized(recent) {
            val last = recent[key]
            if (last != null && now - last < 15000) return
            recent[key] = now
            val it = recent.entries.iterator()
            while (recent.size > 40 && it.hasNext()) { it.next(); it.remove() }
        }

        val dur = fw.optInt("durationS", 8).coerceIn(3, 30)
        val json = JSONObject()
            .put("text", text)
            .put("stack", true)
            .put("durationMs", dur * 1000)
        val icon = fw.optString("icon").trim()
        if (icon.isNotEmpty()) json.put("icon", icon)

        val devs = Awtrix.targets(c, fw.optString("target", "all"))
        Awtrix.bg { Awtrix.forAll(devs) { Awtrix.notify(it, json) } }
    }
}
