package com.x1marc.awtrix_ng_remote

import android.annotation.TargetApi
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

/** Schnellkachel: Anzeige der Uhr an/aus. */
@TargetApi(Build.VERSION_CODES.N)
class PowerTileService : TileService() {

    private fun show(on: Boolean?) {
        val t = qsTile ?: return
        t.state = when (on) {
            true -> Tile.STATE_ACTIVE
            false -> Tile.STATE_INACTIVE
            null -> Tile.STATE_UNAVAILABLE
        }
        t.label = Awtrix.t("Awtrix Anzeige", "Awtrix display")
        t.updateTile()
    }

    override fun onStartListening() {
        super.onStartListening()
        Awtrix.bg {
            val devs = Awtrix.targets(Awtrix.cfg(this), null)
            val on = if (devs.isEmpty()) null
            else Awtrix.deviceInfo(devs[0])?.optBoolean("matrixPower", true)
            android.os.Handler(mainLooper).post { show(on ?: false) }
        }
    }

    override fun onClick() {
        super.onClick()
        Awtrix.bg {
            val devs = Awtrix.targets(Awtrix.cfg(this), null)
            val r = Awtrix.togglePower(devs)
            if (r == null) Awtrix.toast(this, Awtrix.resultMsg(Pair(0, devs.size), ""))
            android.os.Handler(mainLooper).post { show(r ?: false) }
        }
    }
}

/** Schnellkachel: ersten Favoriten senden. */
@TargetApi(Build.VERSION_CODES.N)
class FavTileService : TileService() {
    override fun onStartListening() {
        super.onStartListening()
        val t = qsTile ?: return
        val f = Awtrix.favorite(Awtrix.cfg(this), 0)
        t.label = if (f == null) Awtrix.t("Awtrix Favorit", "Awtrix favourite")
        else "★ " + f.optString("name").take(18)
        t.state = if (f == null) Tile.STATE_UNAVAILABLE else Tile.STATE_INACTIVE
        t.updateTile()
    }

    override fun onClick() {
        super.onClick()
        Awtrix.bg {
            val c = Awtrix.cfg(this)
            val f = Awtrix.favorite(c, 0)
            if (f == null) {
                Awtrix.toast(this, Awtrix.t("Kein Favorit gespeichert", "No favourite saved"))
                return@bg
            }
            val devs = Awtrix.targets(c, null)
            val p = Awtrix.forAll(devs) { d ->
                Awtrix.notify(d, f.optJSONObject("body")
                    ?: org.json.JSONObject().put("text", f.optString("name")))
            }
            Awtrix.toast(this, Awtrix.resultMsg(p, Awtrix.t("Gesendet", "Sent")))
        }
    }
}

/** Schnellkachel: nächste App auf der Uhr. */
@TargetApi(Build.VERSION_CODES.N)
class NextTileService : TileService() {
    override fun onStartListening() {
        super.onStartListening()
        val t = qsTile ?: return
        t.label = Awtrix.t("Awtrix nächste App", "Awtrix next app")
        t.state = Tile.STATE_INACTIVE
        t.updateTile()
    }

    override fun onClick() {
        super.onClick()
        Awtrix.bg {
            val devs = Awtrix.targets(Awtrix.cfg(this), null)
            val p = Awtrix.forAll(devs) { Awtrix.nextApp(it) }
            if (p.first == 0) Awtrix.toast(this, Awtrix.resultMsg(p, ""))
        }
    }
}
