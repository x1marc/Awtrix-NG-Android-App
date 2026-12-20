package com.x1marc.awtrix_ng_remote

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Base64
import android.widget.Toast
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.net.InetSocketAddress
import java.net.Socket
import java.util.Locale

/** Eine Uhr aus der App-Konfiguration. */
data class Dev(
    val host: String,
    val port: Int,
    val name: String,
    val user: String?,
    val pass: String?,
)

/**
 * Gemeinsamer nativer Kern: liest die von Flutter geschriebene Konfiguration
 * (SharedPreferences "flutter.native_cfg") und spricht die AWTRIX-NG-API.
 * Eigener Mini-HTTP-Client per Socket, damit auch PATCH sicher funktioniert.
 */
object Awtrix {
    private const val PREFS = "FlutterSharedPreferences"
    private const val KEY = "flutter.native_cfg"

    fun de(): Boolean = Locale.getDefault().language == "de"
    fun t(de: String, en: String): String = if (de()) de else en

    fun cfg(ctx: Context): JSONObject {
        val s = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY, null) ?: return JSONObject()
        return try { JSONObject(s) } catch (_: Exception) { JSONObject() }
    }

    fun allDevices(c: JSONObject): List<Dev> {
        val out = ArrayList<Dev>()
        val arr = c.optJSONArray("devices") ?: return out
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            val host = o.optString("host")
            if (host.isEmpty()) continue
            out.add(
                Dev(
                    host,
                    o.optInt("port", 80),
                    o.optString("name", host),
                    o.optString("user").ifEmpty { null },
                    o.optString("pass").ifEmpty { null },
                )
            )
        }
        return out
    }

    /** Ziel-Uhren: "all" oder Host. Unbekannter Host -> alle. */
    fun targets(c: JSONObject, target: String?): List<Dev> {
        val all = allDevices(c)
        val t = target ?: c.optString("target", "all")
        if (t == "all" || t.isEmpty()) return all
        val one = all.filter { it.host == t }
        return if (one.isEmpty()) all else one
    }

    fun targetLabel(c: JSONObject): String {
        val all = allDevices(c)
        val t = c.optString("target", "all")
        if (all.isEmpty()) return t("Keine Uhr", "No clock")
        if (t == "all" || all.none { it.host == t }) {
            return if (all.size == 1) all[0].name else t("Alle Uhren", "All clocks")
        }
        return all.first { it.host == t }.name
    }

    // ---------------------------------------------------------------- HTTP

    class Resp(val code: Int, val body: String)

    fun http(d: Dev, method: String, path: String, body: String? = null): Resp {
        return Socket().use { s ->
            s.connect(InetSocketAddress(d.host, d.port), 3000)
            s.soTimeout = 5000
            val bytes = body?.toByteArray(Charsets.UTF_8)
            val sb = StringBuilder()
            sb.append("$method $path HTTP/1.1\r\n")
            sb.append("Host: ${d.host}\r\n")
            sb.append("Connection: close\r\n")
            sb.append("Accept: application/json\r\n")
            if (d.user != null) {
                val tok = Base64.encodeToString(
                    "${d.user}:${d.pass ?: ""}".toByteArray(Charsets.UTF_8),
                    Base64.NO_WRAP
                )
                sb.append("Authorization: Basic $tok\r\n")
            }
            if (bytes != null) {
                sb.append("Content-Type: application/json\r\n")
                sb.append("Content-Length: ${bytes.size}\r\n")
            } else if (method != "GET" && method != "DELETE") {
                sb.append("Content-Length: 0\r\n")
            }
            sb.append("\r\n")
            val out = s.getOutputStream()
            out.write(sb.toString().toByteArray(Charsets.UTF_8))
            if (bytes != null) out.write(bytes)
            out.flush()
            readResp(s.getInputStream())
        }
    }

    private fun readLine(i: InputStream): String? {
        val b = ByteArrayOutputStream()
        while (true) {
            val c = i.read()
            if (c == -1) return if (b.size() == 0) null else b.toString("UTF-8")
            if (c == '\n'.code) break
            if (c != '\r'.code) b.write(c)
        }
        return b.toString("UTF-8")
    }

    private fun readResp(i: InputStream): Resp {
        val status = readLine(i) ?: return Resp(0, "")
        val code = status.split(" ").getOrNull(1)?.toIntOrNull() ?: 0
        var chunked = false
        var len = -1
        while (true) {
            val h = readLine(i) ?: break
            if (h.isEmpty()) break
            val k = h.substringBefore(":").trim().lowercase()
            val v = h.substringAfter(":").trim()
            if (k == "transfer-encoding" && v.lowercase().contains("chunked")) chunked = true
            if (k == "content-length") len = v.toIntOrNull() ?: -1
        }
        val body = ByteArrayOutputStream()
        try {
            if (chunked) {
                while (true) {
                    val l = readLine(i) ?: break
                    val n = l.substringBefore(";").trim().toIntOrNull(16) ?: break
                    if (n == 0) break
                    val buf = ByteArray(n)
                    var r = 0
                    while (r < n) {
                        val x = i.read(buf, r, n - r)
                        if (x < 0) break
                        r += x
                    }
                    body.write(buf, 0, r)
                    readLine(i)
                }
            } else {
                val buf = ByteArray(4096)
                var left = len
                while (left != 0) {
                    val x = i.read(buf, 0, if (left > 0) minOf(left, buf.size) else buf.size)
                    if (x < 0) break
                    body.write(buf, 0, x)
                    if (left > 0) left -= x
                }
            }
        } catch (_: Exception) {
            // Timeout beim Lesen des Bodys: Status zählt.
        }
        return Resp(code, body.toString("UTF-8"))
    }

    fun ok(r: Resp) = r.code in 200..299

    // ------------------------------------------------------------ Aktionen

    fun deviceInfo(d: Dev): JSONObject? = try {
        val r = http(d, "GET", "/api/v1/device")
        if (ok(r)) JSONObject(r.body) else null
    } catch (_: Exception) { null }

    fun power(d: Dev, on: Boolean) =
        http(d, "PATCH", "/api/v1/display", JSONObject().put("power", on).toString())

    fun brightness(d: Dev, v: Int) =
        http(d, "PATCH", "/api/v1/settings",
            JSONObject().put("brightness", v.coerceIn(0, 255)).toString())

    fun notify(d: Dev, body: JSONObject) =
        http(d, "POST", "/api/v1/notifications", body.toString())

    fun text(d: Dev, text: String) =
        notify(d, JSONObject().put("text", text).put("stack", true))

    fun nextApp(d: Dev) = http(d, "POST", "/api/v1/apps/next")

    fun moodlight(d: Dev, hex: String): Resp {
        val h = hex.removePrefix("#")
        val v = h.toIntOrNull(16) ?: 0xFFA03C
        val arr = JSONArray().put((v shr 16) and 255).put((v shr 8) and 255).put(v and 255)
        return http(d, "PUT", "/api/v1/display/moodlight",
            JSONObject().put("color", arr).put("brightness", 120).toString())
    }

    fun moodlightOff(d: Dev) = http(d, "DELETE", "/api/v1/display/moodlight")

    fun favorite(c: JSONObject, i: Int): JSONObject? =
        c.optJSONArray("favorites")?.optJSONObject(i)

    /** Führt [f] für alle Ziele aus; Ergebnis: (erfolgreich, gesamt). */
    fun forAll(devs: List<Dev>, f: (Dev) -> Resp): Pair<Int, Int> {
        var n = 0
        for (d in devs) {
            try { if (ok(f(d))) n++ } catch (_: Exception) {}
        }
        return Pair(n, devs.size)
    }

    /** Anzeige umschalten: Zustand der ersten Ziel-Uhr lesen, alle umschalten. */
    fun togglePower(devs: List<Dev>): Boolean? {
        if (devs.isEmpty()) return null
        val cur = deviceInfo(devs[0])?.optBoolean("matrixPower", true) ?: true
        val next = !cur
        val (n, _) = forAll(devs) { power(it, next) }
        return if (n > 0) next else null
    }

    fun stepBrightness(devs: List<Dev>, delta: Int): Int? {
        if (devs.isEmpty()) return null
        val cur = deviceInfo(devs[0])?.optInt("brightness", 120) ?: 120
        val next = (cur + delta).coerceIn(1, 255)
        val (n, _) = forAll(devs) { brightness(it, next) }
        return if (n > 0) next else null
    }

    // ------------------------------------------------------------- Helfer

    private val main = Handler(Looper.getMainLooper())

    fun toast(ctx: Context, msg: String) {
        val app = ctx.applicationContext
        main.post { Toast.makeText(app, msg, Toast.LENGTH_SHORT).show() }
    }

    fun bg(f: () -> Unit) = Thread { try { f() } catch (_: Throwable) {} }.start()

    fun resultMsg(p: Pair<Int, Int>, okMsg: String): String =
        when {
            p.second == 0 -> t("Keine Uhr eingerichtet", "No clock set up")
            p.first == 0 -> t("Uhr nicht erreichbar", "Clock not reachable")
            p.first < p.second -> "$okMsg (${p.first}/${p.second})"
            else -> okMsg
        }
}
