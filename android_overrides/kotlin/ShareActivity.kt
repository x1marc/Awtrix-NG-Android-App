package com.x1marc.awtrix_ng_remote

import android.app.Activity
import android.content.Intent
import android.os.Bundle

/** Unsichtbare Activity: geteilten Text als Benachrichtigung an die Uhr senden. */
class ShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val i = intent
        var text = ""
        if (i?.action == Intent.ACTION_SEND) {
            text = i.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
                ?: i.getStringExtra(Intent.EXTRA_SUBJECT) ?: ""
        }
        text = text.replace(Regex("\\s+"), " ").trim().take(240)
        val app = applicationContext
        if (text.isEmpty()) {
            Awtrix.toast(app, Awtrix.t("Kein Text zum Senden", "No text to send"))
        } else {
            Awtrix.bg {
                val devs = Awtrix.targets(Awtrix.cfg(app), null)
                val p = Awtrix.forAll(devs) { Awtrix.text(it, text) }
                Awtrix.toast(app, Awtrix.resultMsg(p, Awtrix.t("An die Uhr gesendet", "Sent to clock")))
            }
        }
        finish()
    }
}
