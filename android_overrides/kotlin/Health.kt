package com.x1marc.awtrix_ng_remote

import android.app.Activity
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.widget.ScrollView
import android.widget.TextView
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.HealthConnectFeatures
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.ActiveCaloriesBurnedRecord
import androidx.health.connect.client.records.BloodGlucoseRecord
import androidx.health.connect.client.records.BloodPressureRecord
import androidx.health.connect.client.records.BodyTemperatureRecord
import androidx.health.connect.client.records.HeartRateRecord
import androidx.health.connect.client.records.OxygenSaturationRecord
import androidx.health.connect.client.records.RestingHeartRateRecord
import androidx.health.connect.client.records.SleepSessionRecord
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.records.WeightRecord
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.request.ReadRecordsRequest
import androidx.health.connect.client.time.TimeRangeFilter
import kotlinx.coroutines.runBlocking
import org.json.JSONArray
import org.json.JSONObject
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale

/** Ein gelesener Wert: Anzeige-Text, Zeitpunkt, Textfarbe. */
data class HVal(val text: String, val time: Instant, val color: Int? = null)

/**
 * Health Connect: ausgewählte Werte lesen und als eigene Apps
 * ("health_<key>") an die Uhr schicken – im Vordergrund und per Alarm im
 * Hintergrund (dafür braucht es die Hintergrund-Leseberechtigung).
 */
object Health {
    const val PROVIDER = "com.google.android.apps.healthdata"
    const val BG_PERM = "android.permission.health.READ_HEALTH_DATA_IN_BACKGROUND"
    private const val ACTION = "com.x1marc.awtrix.HEALTH"
    private const val REQ = 4712

    val KEYS = listOf(
        "glucose", "heart_rate", "resting_hr", "steps", "calories",
        "weight", "blood_pressure", "spo2", "temperature", "sleep",
    )

    fun perm(key: String): String = when (key) {
        "glucose" -> HealthPermission.getReadPermission(BloodGlucoseRecord::class)
        "heart_rate" -> HealthPermission.getReadPermission(HeartRateRecord::class)
        "resting_hr" -> HealthPermission.getReadPermission(RestingHeartRateRecord::class)
        "steps" -> HealthPermission.getReadPermission(StepsRecord::class)
        "calories" -> HealthPermission.getReadPermission(ActiveCaloriesBurnedRecord::class)
        "weight" -> HealthPermission.getReadPermission(WeightRecord::class)
        "blood_pressure" -> HealthPermission.getReadPermission(BloodPressureRecord::class)
        "spo2" -> HealthPermission.getReadPermission(OxygenSaturationRecord::class)
        "temperature" -> HealthPermission.getReadPermission(BodyTemperatureRecord::class)
        else -> HealthPermission.getReadPermission(SleepSessionRecord::class)
    }

    /** 0 = verfügbar, 1 = Health Connect fehlt/Update nötig, 2 = nicht unterstützt. */
    fun status(ctx: Context): Int = when (HealthConnectClient.getSdkStatus(ctx, PROVIDER)) {
        HealthConnectClient.SDK_AVAILABLE -> 0
        HealthConnectClient.SDK_UNAVAILABLE_PROVIDER_UPDATE_REQUIRED -> 1
        else -> 2
    }

    fun client(ctx: Context): HealthConnectClient? =
        if (status(ctx) == 0) HealthConnectClient.getOrCreate(ctx) else null

    fun granted(ctx: Context): Set<String> {
        val c = client(ctx) ?: return emptySet()
        return try {
            runBlocking { c.permissionController.getGrantedPermissions() }
        } catch (_: Throwable) { emptySet() }
    }

    /** Hintergrund-Lesen nur anfragen, wenn Health Connect es unterstützt –
     *  eine unbekannte Berechtigung kann die ganze Anfrage scheitern lassen. */
    fun bgAvailable(ctx: Context): Boolean = try {
        val c = client(ctx)
        c != null && c.features.getFeatureStatus(
            HealthConnectFeatures.FEATURE_READ_HEALTH_DATA_IN_BACKGROUND
        ) == HealthConnectFeatures.FEATURE_STATUS_AVAILABLE
    } catch (_: Throwable) { false }

    fun requestPerms(ctx: Context, keys: List<String>): Set<String> {
        val perms = keys.map { perm(it) }.toMutableSet()
        if (bgAvailable(ctx)) perms.add(BG_PERM)
        return perms
    }

    fun cfg(c: JSONObject): JSONObject = c.optJSONObject("health") ?: JSONObject()

    private fun fmt(v: Double, dec: Int): String =
        String.format(Locale.US, "%.${dec}f", v).let {
            if (Awtrix.de()) it.replace('.', ',') else it
        }

    private val ago2d: TimeRangeFilter
        get() = TimeRangeFilter.after(Instant.now().minus(Duration.ofDays(2)))

    private val today: TimeRangeFilter
        get() {
            val start = LocalDate.now().atStartOfDay(ZoneId.systemDefault()).toInstant()
            return TimeRangeFilter.between(start, Instant.now())
        }

    /** Liest einen Wert; null, wenn keine Daten/keine Berechtigung. */
    fun read(ctx: Context, key: String, h: JSONObject): HVal? {
        val c = client(ctx) ?: return null
        return try {
            runBlocking {
                when (key) {
                    "glucose" -> {
                        val r = c.readRecords(ReadRecordsRequest(BloodGlucoseRecord::class,
                            ago2d, ascendingOrder = false, pageSize = 1)).records.firstOrNull()
                            ?: return@runBlocking null
                        val mgdl = r.level.inMilligramsPerDeciliter
                        val low = h.optDouble("low", 70.0)
                        val high = h.optDouble("high", 180.0)
                        val col = when {
                            mgdl < low -> 0xFF3030
                            mgdl > high -> 0xFFA000
                            else -> 0x30FF60
                        }
                        val txt = if (h.optString("glucoseUnit") == "mmol")
                            fmt(r.level.inMillimolesPerLiter, 1) + " mmol"
                        else "${mgdl.toInt()} mg/dl"
                        HVal(txt, r.time, col)
                    }
                    "heart_rate" -> {
                        val r = c.readRecords(ReadRecordsRequest(HeartRateRecord::class,
                            ago2d, ascendingOrder = false, pageSize = 1)).records.firstOrNull()
                            ?: return@runBlocking null
                        val s = r.samples.maxByOrNull { it.time } ?: return@runBlocking null
                        HVal("${s.beatsPerMinute} bpm", s.time)
                    }
                    "resting_hr" -> {
                        val r = c.readRecords(ReadRecordsRequest(RestingHeartRateRecord::class,
                            TimeRangeFilter.after(Instant.now().minus(Duration.ofDays(7))),
                            ascendingOrder = false, pageSize = 1)).records.firstOrNull()
                            ?: return@runBlocking null
                        HVal("${r.beatsPerMinute} bpm", r.time)
                    }
                    "steps" -> {
                        val a = c.aggregate(AggregateRequest(setOf(StepsRecord.COUNT_TOTAL), today))
                        val n = a[StepsRecord.COUNT_TOTAL] ?: 0L
                        HVal("$n", Instant.now())
                    }
                    "calories" -> {
                        val a = c.aggregate(AggregateRequest(
                            setOf(ActiveCaloriesBurnedRecord.ACTIVE_CALORIES_TOTAL), today))
                        val e = a[ActiveCaloriesBurnedRecord.ACTIVE_CALORIES_TOTAL]
                            ?: return@runBlocking null
                        HVal("${e.inKilocalories.toInt()} kcal", Instant.now())
                    }
                    "weight" -> {
                        val r = c.readRecords(ReadRecordsRequest(WeightRecord::class,
                            TimeRangeFilter.after(Instant.now().minus(Duration.ofDays(60))),
                            ascendingOrder = false, pageSize = 1)).records.firstOrNull()
                            ?: return@runBlocking null
                        HVal(fmt(r.weight.inKilograms, 1) + " kg", r.time)
                    }
                    "blood_pressure" -> {
                        val r = c.readRecords(ReadRecordsRequest(BloodPressureRecord::class,
                            TimeRangeFilter.after(Instant.now().minus(Duration.ofDays(14))),
                            ascendingOrder = false, pageSize = 1)).records.firstOrNull()
                            ?: return@runBlocking null
                        HVal("${r.systolic.inMillimetersOfMercury.toInt()}/" +
                            "${r.diastolic.inMillimetersOfMercury.toInt()}", r.time)
                    }
                    "spo2" -> {
                        val r = c.readRecords(ReadRecordsRequest(OxygenSaturationRecord::class,
                            ago2d, ascendingOrder = false, pageSize = 1)).records.firstOrNull()
                            ?: return@runBlocking null
                        HVal("${r.percentage.value.toInt()}%", r.time)
                    }
                    "temperature" -> {
                        val r = c.readRecords(ReadRecordsRequest(BodyTemperatureRecord::class,
                            TimeRangeFilter.after(Instant.now().minus(Duration.ofDays(7))),
                            ascendingOrder = false, pageSize = 1)).records.firstOrNull()
                            ?: return@runBlocking null
                        HVal(fmt(r.temperature.inCelsius, 1) + "°C", r.time)
                    }
                    else -> { // sleep: letzte Schlafphase
                        val r = c.readRecords(ReadRecordsRequest(SleepSessionRecord::class,
                            TimeRangeFilter.after(Instant.now().minus(Duration.ofDays(2))),
                            ascendingOrder = false, pageSize = 1)).records.firstOrNull()
                            ?: return@runBlocking null
                        val m = Duration.between(r.startTime, r.endTime).toMinutes()
                        HVal("${m / 60}h${(m % 60).toString().padStart(2, '0')}", r.endTime)
                    }
                }
            }
        } catch (_: Throwable) {
            null // keine Berechtigung, kein Datensatz, Hintergrund nicht erlaubt …
        }
    }

    /** Liest alle gewählten Werte (für die Vorschau in der App). */
    fun readAll(ctx: Context): JSONObject {
        val h = cfg(Awtrix.cfg(ctx))
        val out = JSONObject()
        val metrics = h.optJSONObject("metrics") ?: JSONObject()
        for (k in KEYS) {
            if (metrics.optJSONObject(k)?.optBoolean("on", false) != true) continue
            val v = read(ctx, k, h) ?: continue
            out.put(k, JSONObject().put("text", v.text).put("time", v.time.toEpochMilli()))
        }
        return out
    }

    /** Liest und sendet alle gewählten Werte. Ergebnis: Anzahl gesendeter Werte. */
    fun push(ctx: Context): Int {
        val c = Awtrix.cfg(ctx)
        val h = cfg(c)
        if (!h.optBoolean("enabled", false)) return 0
        val devs = Awtrix.targets(c, h.optString("target", "all"))
        val metrics = h.optJSONObject("metrics") ?: JSONObject()
        val staleMin = h.optInt("staleMin", 30)
        var sent = 0
        for (k in KEYS) {
            val m = metrics.optJSONObject(k)
            val name = "health_$k"
            if (m?.optBoolean("on", false) != true) continue
            val v = read(ctx, k, h) ?: continue
            val old = Duration.between(v.time, Instant.now()).toMinutes() > staleMin &&
                k in setOf("glucose", "heart_rate", "spo2")
            val color = if (old) 0x808080 else (v.color ?: 0xFFFFFF)
            val body = JSONObject().put("text", v.text)
                .put("textColor", JSONArray()
                    .put((color shr 16) and 255).put((color shr 8) and 255).put(color and 255))
            val icon = m.optString("icon").trim()
            if (icon.isNotEmpty()) body.put("icon", icon)
            val p = Awtrix.forAll(devs) {
                Awtrix.http(it, "PUT", "/api/v1/apps/pushed/$name", body.toString())
            }
            if (p.first > 0) sent++
        }
        return sent
    }

    /** Apps abgewählter Werte von der Uhr entfernen. */
    fun cleanup(ctx: Context) {
        val c = Awtrix.cfg(ctx)
        val h = cfg(c)
        val metrics = h.optJSONObject("metrics") ?: JSONObject()
        val devs = Awtrix.targets(c, "all")
        for (k in KEYS) {
            val on = h.optBoolean("enabled", false) &&
                metrics.optJSONObject(k)?.optBoolean("on", false) == true
            if (!on) Awtrix.forAll(devs) { Awtrix.http(it, "DELETE", "/api/v1/apps/health_$k") }
        }
    }

    private fun pending(ctx: Context): PendingIntent = PendingIntent.getBroadcast(
        ctx, REQ, Intent(ctx, HealthReceiver::class.java).setAction(ACTION),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    /** Nächsten Hintergrund-Lauf planen (oder abbestellen). */
    fun reschedule(ctx: Context) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val pi = pending(ctx)
        am.cancel(pi)
        val h = cfg(Awtrix.cfg(ctx))
        if (!h.optBoolean("enabled", false)) return
        val min = h.optInt("intervalMin", 15).coerceIn(5, 120)
        val at = System.currentTimeMillis() + min * 60_000L
        if (android.os.Build.VERSION.SDK_INT >= 23) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
        } else {
            am.set(AlarmManager.RTC_WAKEUP, at, pi)
        }
    }
}

/** Hintergrund-Lauf: Werte senden, nächsten Lauf planen. */
class HealthReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        val pending = goAsync()
        Awtrix.bg {
            try {
                Health.push(ctx)
                Health.reschedule(ctx)
            } finally {
                pending.finish()
            }
        }
    }
}

/** Von Health Connect verlangte Erklärung, wofür die Daten genutzt werden. */
class HealthRationaleActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val tv = TextView(this)
        val pad = (20 * resources.displayMetrics.density).toInt()
        tv.setPadding(pad, pad, pad, pad)
        tv.textSize = 16f
        tv.text = Awtrix.t(
            "Awtrix NG App – Datenschutz\n\n" +
                "Die App liest nur die Gesundheitswerte, die du in der App auswählst " +
                "(z. B. Blutzucker, Puls, Schritte), und schickt sie ausschließlich über " +
                "dein lokales WLAN an deine AWTRIX-NG-Uhr, damit sie dort angezeigt werden.\n\n" +
                "Es werden keine Daten gespeichert, ins Internet übertragen oder an Dritte " +
                "weitergegeben. Du kannst die Berechtigungen jederzeit in Health Connect entziehen.",
            "Awtrix NG App – Privacy\n\n" +
                "The app only reads the health values you select in the app (e.g. blood " +
                "glucose, heart rate, steps) and sends them only over your local Wi-Fi to " +
                "your AWTRIX NG clock so they are shown there.\n\n" +
                "No data is stored, sent to the internet or shared with third parties. You " +
                "can revoke the permissions in Health Connect at any time."
        )
        val sv = ScrollView(this)
        sv.addView(tv)
        setContentView(sv)
    }
}
