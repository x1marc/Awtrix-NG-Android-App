"""Ergänzt das von `flutter create` erzeugte AndroidManifest.xml (CI-Schritt).

App-Name, Berechtigungen, <queries>, Widget, Schnellkacheln, Teilen-Ziel,
Benachrichtigungs-Listener und Zeitplan-Empfänger.
"""
import re
import sys

path = sys.argv[1]
m = open(path, encoding="utf-8").read()

# App-Name auf dem Handy
m = re.sub(r'android:label="[^"]*"', 'android:label="Awtrix NG App"', m, count=1)

perms = [
    '<uses-permission android:name="android.permission.INTERNET"/>',
    '<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>',
    '<uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM" android:maxSdkVersion="32"/>',
    '<uses-permission android:name="android.permission.USE_EXACT_ALARM"/>',
    '<uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>',
] + [
    f'<uses-permission android:name="android.permission.health.{p}"/>'
    for p in (
        "READ_BLOOD_GLUCOSE", "READ_HEART_RATE", "READ_RESTING_HEART_RATE",
        "READ_STEPS", "READ_ACTIVE_CALORIES_BURNED", "READ_WEIGHT",
        "READ_BLOOD_PRESSURE", "READ_OXYGEN_SATURATION", "READ_BODY_TEMPERATURE",
        "READ_SLEEP", "READ_HEALTH_DATA_IN_BACKGROUND",
    )
]
add = "".join(f"    {p}\n" for p in perms if p.split('"')[1] not in m)

queries = """    <queries>
        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>
        <intent><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent>
        <package android:name="com.google.android.apps.healthdata"/>
    </queries>
"""
if "<queries>" in m:
    # vorhandenes (von Flutter erzeugtes) <queries> ergänzen
    m = m.replace(
        "<queries>",
        '<queries>\n        <intent><action android:name="android.intent.action.VIEW"/><data android:scheme="https"/></intent>'
        '\n        <intent><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent>'
        '\n        <package android:name="com.google.android.apps.healthdata"/>',
        1,
    )
    queries = ""

m = m.replace("<application", add + queries + "    <application", 1)

components = """
        <!-- Home-Screen-Widget -->
        <receiver android:name=".AwtrixWidget" android:exported="true" android:label="Awtrix NG">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE"/>
            </intent-filter>
            <meta-data android:name="android.appwidget.provider" android:resource="@xml/awtrix_widget_info"/>
        </receiver>

        <!-- Schnellkacheln -->
        <service android:name=".PowerTileService" android:exported="true"
            android:label="Awtrix" android:icon="@drawable/ic_tile_power"
            android:permission="android.permission.BIND_QUICK_SETTINGS_TILE">
            <intent-filter><action android:name="android.service.quicksettings.action.QS_TILE"/></intent-filter>
        </service>
        <service android:name=".FavTileService" android:exported="true"
            android:label="Awtrix ★" android:icon="@drawable/ic_tile_star"
            android:permission="android.permission.BIND_QUICK_SETTINGS_TILE">
            <intent-filter><action android:name="android.service.quicksettings.action.QS_TILE"/></intent-filter>
        </service>
        <service android:name=".NextTileService" android:exported="true"
            android:label="Awtrix ▶" android:icon="@drawable/ic_tile_next"
            android:permission="android.permission.BIND_QUICK_SETTINGS_TILE">
            <intent-filter><action android:name="android.service.quicksettings.action.QS_TILE"/></intent-filter>
        </service>

        <!-- Teilen an die Uhr -->
        <activity android:name=".ShareActivity" android:exported="true"
            android:label="Awtrix NG"
            android:theme="@android:style/Theme.Translucent.NoTitleBar"
            android:excludeFromRecents="true" android:noHistory="true">
            <intent-filter>
                <action android:name="android.intent.action.SEND"/>
                <category android:name="android.intent.category.DEFAULT"/>
                <data android:mimeType="text/plain"/>
            </intent-filter>
        </activity>

        <!-- Benachrichtigungen weiterleiten -->
        <service android:name=".NotifyForwardService" android:exported="true"
            android:label="Awtrix NG App"
            android:permission="android.permission.BIND_NOTIFICATION_LISTENER_SERVICE">
            <intent-filter><action android:name="android.service.notification.NotificationListenerService"/></intent-filter>
        </service>

        <!-- Health Connect: Erklärung + Hintergrund-Lauf -->
        <activity android:name=".HealthRationaleActivity" android:exported="true"
            android:label="Awtrix NG App">
            <intent-filter>
                <action android:name="androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE"/>
            </intent-filter>
        </activity>
        <activity-alias android:name="ViewPermissionUsageActivity" android:exported="true"
            android:targetActivity=".HealthRationaleActivity"
            android:permission="android.permission.START_VIEW_PERMISSION_USAGE">
            <intent-filter>
                <action android:name="android.intent.action.VIEW_PERMISSION_USAGE"/>
                <category android:name="android.intent.category.HEALTH_PERMISSIONS"/>
            </intent-filter>
        </activity-alias>
        <receiver android:name=".HealthReceiver" android:exported="false"/>

        <!-- In-App-Update: heruntergeladene APK an den Installer geben -->
        <provider android:name="androidx.core.content.FileProvider"
            android:authorities="${applicationId}.updates"
            android:exported="false" android:grantUriPermissions="true">
            <meta-data android:name="android.support.FILE_PROVIDER_PATHS"
                android:resource="@xml/update_paths"/>
        </provider>

        <!-- Zeitpläne -->
        <receiver android:name=".ScheduleReceiver" android:exported="false">
            <intent-filter>
                <action android:name="android.intent.action.BOOT_COMPLETED"/>
                <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
                <action android:name="android.intent.action.TIME_SET"/>
                <action android:name="android.intent.action.TIMEZONE_CHANGED"/>
            </intent-filter>
        </receiver>
"""
idx = m.rfind("</application>")
m = m[:idx] + components + "    " + m[idx:]

open(path, "w", encoding="utf-8").write(m)
print(m)
