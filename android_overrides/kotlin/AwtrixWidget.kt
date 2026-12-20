package com.x1marc.awtrix_ng_remote

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews

/** Home-Screen-Widget: Anzeige an/aus, Helligkeit −/+, nächste App, 2 Favoriten. */
class AwtrixWidget : AppWidgetProvider() {

    companion object {
        const val A_POWER = "com.x1marc.awtrix.W_POWER"
        const val A_MINUS = "com.x1marc.awtrix.W_MINUS"
        const val A_PLUS = "com.x1marc.awtrix.W_PLUS"
        const val A_NEXT = "com.x1marc.awtrix.W_NEXT"
        const val A_FAV = "com.x1marc.awtrix.W_FAV"

        /** Alle Widgets neu zeichnen (z. B. nach Konfigurationsänderung). */
        fun updateAll(ctx: Context) {
            val m = AppWidgetManager.getInstance(ctx)
            val ids = m.getAppWidgetIds(ComponentName(ctx, AwtrixWidget::class.java))
            for (id in ids) m.updateAppWidget(id, build(ctx))
        }

        private fun pi(ctx: Context, action: String, req: Int, extra: Int = -1): PendingIntent {
            val i = Intent(ctx, AwtrixWidget::class.java).setAction(action)
            if (extra >= 0) i.putExtra("fav", extra)
            return PendingIntent.getBroadcast(
                ctx, req, i,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        }

        fun build(ctx: Context): RemoteViews {
            val c = Awtrix.cfg(ctx)
            val v = RemoteViews(ctx.packageName, R.layout.awtrix_widget)
            v.setTextViewText(R.id.w_title, Awtrix.targetLabel(c))
            v.setOnClickPendingIntent(R.id.w_power, pi(ctx, A_POWER, 1))
            v.setOnClickPendingIntent(R.id.w_minus, pi(ctx, A_MINUS, 2))
            v.setOnClickPendingIntent(R.id.w_plus, pi(ctx, A_PLUS, 3))
            v.setOnClickPendingIntent(R.id.w_next, pi(ctx, A_NEXT, 4))
            val open = PendingIntent.getActivity(
                ctx, 5, Intent(ctx, MainActivity::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            v.setOnClickPendingIntent(R.id.w_title, open)

            val favIds = intArrayOf(R.id.w_fav1, R.id.w_fav2)
            for (k in favIds.indices) {
                val f = Awtrix.favorite(c, k)
                if (f == null) {
                    v.setViewVisibility(favIds[k], View.GONE)
                } else {
                    v.setViewVisibility(favIds[k], View.VISIBLE)
                    val name = f.optString("name").ifEmpty { "★ ${k + 1}" }
                    v.setTextViewText(favIds[k], "★ $name")
                    v.setOnClickPendingIntent(favIds[k], pi(ctx, A_FAV, 10 + k, k))
                }
            }
            return v
        }
    }

    override fun onUpdate(ctx: Context, m: AppWidgetManager, ids: IntArray) {
        for (id in ids) m.updateAppWidget(id, build(ctx))
    }

    override fun onReceive(ctx: Context, intent: Intent) {
        super.onReceive(ctx, intent)
        val a = intent.action ?: return
        if (a !in setOf(A_POWER, A_MINUS, A_PLUS, A_NEXT, A_FAV)) return
        val fav = intent.getIntExtra("fav", 0)
        val pending = goAsync()
        Awtrix.bg {
            try {
                val c = Awtrix.cfg(ctx)
                val devs = Awtrix.targets(c, null)
                val msg = when (a) {
                    A_POWER -> when (Awtrix.togglePower(devs)) {
                        true -> Awtrix.t("Anzeige an", "Display on")
                        false -> Awtrix.t("Anzeige aus", "Display off")
                        null -> Awtrix.resultMsg(Pair(0, devs.size), "")
                    }
                    A_MINUS, A_PLUS -> {
                        val b = Awtrix.stepBrightness(devs, if (a == A_PLUS) 32 else -32)
                        if (b != null) Awtrix.t("Helligkeit $b", "Brightness $b")
                        else Awtrix.resultMsg(Pair(0, devs.size), "")
                    }
                    A_NEXT -> Awtrix.resultMsg(
                        Awtrix.forAll(devs) { Awtrix.nextApp(it) },
                        Awtrix.t("Nächste App", "Next app"))
                    else -> {
                        val f = Awtrix.favorite(c, fav)
                        if (f == null) Awtrix.t("Kein Favorit", "No favourite")
                        else Awtrix.resultMsg(
                            Awtrix.forAll(devs) { d ->
                                Awtrix.notify(d, f.optJSONObject("body")
                                    ?: org.json.JSONObject().put("text", f.optString("name")))
                            },
                            Awtrix.t("Gesendet", "Sent"))
                    }
                }
                Awtrix.toast(ctx, msg)
            } finally {
                pending.finish()
            }
        }
    }
}
