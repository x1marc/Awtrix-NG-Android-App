package com.x1marc.awtrix_ng_remote

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.View
import android.view.autofill.AutofillManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // MIUI / HyperOS (Xiaomi/Redmi) legt über das Autofill-Framework einen
    // grauen Balken in die Eingabefelder. Unter Android 14 wird
    // importantForAutofill im onCreate teils ignoriert, darum setzen wir es
    // mehrfach im Lifecycle (auch bei Fokuswechsel) und brechen laufende
    // Autofill-Sessions ab.
    private fun killAutofill() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            window.decorView.importantForAutofill =
                View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS
            try {
                getSystemService(AutofillManager::class.java)?.cancel()
            } catch (_: Throwable) {
                // ignorieren – nicht kritisch
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        killAutofill()
    }

    override fun onResume() {
        super.onResume()
        killAutofill()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) killAutofill()
    }

    private var healthResult: MethodChannel.Result? = null

    @Deprecated("Activity-Result über startActivityForResult (FlutterActivity)")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 9101) {
            val r = healthResult
            healthResult = null
            Awtrix.bg {
                val g = Health.granted(this).toList()
                runOnUiThread { r?.success(g) }
            }
        }
    }

    private fun listenerEnabled(): Boolean {
        val s = Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
            ?: return false
        return s.contains(packageName)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "awtrix/native")
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "isListenerEnabled" -> result.success(listenerEnabled())
                        "openListenerSettings" -> {
                            startActivity(
                                Intent("android.settings.ACTION_NOTIFICATION_LISTENER_SETTINGS")
                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            )
                            result.success(null)
                        }
                        "openAppSettings" -> {
                            startActivity(
                                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                                    .setData(Uri.parse("package:$packageName"))
                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            )
                            result.success(null)
                        }
                        "requestPinWidget" -> {
                            val m = AppWidgetManager.getInstance(this)
                            if (Build.VERSION.SDK_INT >= 26 && m.isRequestPinAppWidgetSupported) {
                                m.requestPinAppWidget(
                                    ComponentName(this, AwtrixWidget::class.java), null, null
                                )
                            } else {
                                Awtrix.toast(
                                    this,
                                    Awtrix.t(
                                        "Bitte lange auf den Startbildschirm tippen → Widgets → Awtrix NG",
                                        "Long-press the home screen → Widgets → Awtrix NG"
                                    )
                                )
                            }
                            result.success(null)
                        }
                        "refresh" -> {
                            AwtrixWidget.updateAll(this)
                            Schedules.reschedule(this)
                            Health.reschedule(this)
                            result.success(null)
                        }
                        "healthStatus" -> Awtrix.bg {
                            val st = Health.status(this)
                            val g = if (st == 0) Health.granted(this).toList() else emptyList()
                            val perms = HashMap<String, String>()
                            if (st == 0) for (k in Health.KEYS) perms[k] = Health.perm(k)
                            runOnUiThread {
                                result.success(mapOf(
                                    "status" to st, "granted" to g, "perms" to perms,
                                    "bgPerm" to Health.BG_PERM))
                            }
                        }
                        "healthRequest" -> {
                            val keys = (call.argument<List<String>>("keys") ?: emptyList())
                            if (Health.status(this) != 0) {
                                result.success(emptyList<String>())
                            } else {
                                healthResult = result
                                @Suppress("DEPRECATION")
                                startActivityForResult(Health.requestIntent(this, keys), 9101)
                            }
                        }
                        "healthRead" -> Awtrix.bg {
                            val j = Health.readAll(this).toString()
                            runOnUiThread { result.success(j) }
                        }
                        "healthSendNow" -> Awtrix.bg {
                            Health.cleanup(this)
                            val n = Health.push(this)
                            Health.reschedule(this)
                            runOnUiThread { result.success(n) }
                        }
                        "openHealthConnect" -> {
                            val st = Health.status(this)
                            val i = if (st == 1) {
                                Intent(Intent.ACTION_VIEW, Uri.parse(
                                    "market://details?id=${Health.PROVIDER}&url=healthconnect%3A%2F%2Fonboarding"))
                            } else if (Build.VERSION.SDK_INT >= 34) {
                                Intent("android.health.connect.action.MANAGE_HEALTH_PERMISSIONS")
                                    .putExtra(Intent.EXTRA_PACKAGE_NAME, packageName)
                            } else {
                                Intent("androidx.health.ACTION_HEALTH_CONNECT_SETTINGS")
                            }
                            try {
                                startActivity(i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                            } catch (_: Exception) {
                                startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(
                                    "https://play.google.com/store/apps/details?id=${Health.PROVIDER}"))
                                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                            }
                            result.success(null)
                        }
                        "getApps" -> {
                            val pm = packageManager
                            val i = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
                            val seen = HashSet<String>()
                            val out = ArrayList<Map<String, String>>()
                            for (ri in pm.queryIntentActivities(i, 0)) {
                                val pkg = ri.activityInfo?.packageName ?: continue
                                if (pkg == packageName || !seen.add(pkg)) continue
                                out.add(mapOf("pkg" to pkg, "label" to ri.loadLabel(pm).toString()))
                            }
                            result.success(out)
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("ERR", e.message, null)
                }
            }
    }
}
