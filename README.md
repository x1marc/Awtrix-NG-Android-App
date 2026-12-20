# AWTRIX NG Android App

Eine **Android-App**, um eine **[AWTRIX NG](https://blueforcer.github.io/awtrix-ng/)**-Uhr
**lokal im WLAN** zu steuern und komplett einzustellen – ganz ohne Cloud und ohne
MQTT-Broker. Die App spricht direkt die lokale **HTTP-API** der Uhr (`/api/v1/…`).

<p align="center">
  <b>☕ Gefällt dir dieses Projekt? Dann spendier mir gern einen Kaffee!</b><br><br>
  <a href="https://buymeacoffee.com/x1marc"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-yellow.png" alt="Buy Me A Coffee" height="60"></a>
</p>

---

## ✨ Funktionen

### Verbinden
- 🔎 **Uhr automatisch finden** im WLAN (UDP-Broadcast `FIND_AWTRIXNG`) **oder per IP/Hostname**
- 🔐 **Login (Basic Auth):** Benutzer + Passwort pro Uhr hinterlegen, falls der Webserver
  der Uhr geschützt ist (in der Liste auf **✏️** tippen)
- 💾 Mehrere Uhren werden gespeichert; **„An alle senden"** verschickt eine Nachricht an alle

### Steuern
- 🔔 **Benachrichtigungs-Composer:** Text, Farbe, **Icon** (Auswahl von der Uhr),
  Effekte (Regenbogen, Blinken, Ein-/Ausblenden, Halten, Aufwecken, Stapeln),
  **Anzeigedauer**, **Scroll-Tempo**, **Fortschrittsbalken**, **Sound (RTTTL)** und **Vorlagen**
- 🖥️ **Display:** an/aus, **Helligkeit**, Wetter-**Overlay** (Regen/Schnee/…)
- 💡 **Stimmungslicht** inkl. **Favoriten-Farben**
- 🚦 **Status-LEDs** (1–3) in beliebiger Farbe setzen/aus
- 📊 **Sensor-Karte:** Temperatur, Luftfeuchte, Helligkeit, Akku, freier RAM

### Apps & Kreatives
- ◀ ▶ **Apps** blättern, **aktivieren/deaktivieren, sortieren (ziehen), löschen**
- 🧩 **Eigene App bauen:** dauerhafte App mit Text, Icon, Farbe, Regenbogen, Dauer, Tempo
- 🎨 **Pixel-Editor:** direkt auf der 8×32-Matrix malen und als App speichern oder kurz anzeigen;
  im **Icon-Modus (8×8)** mehrere Frames zeichnen und als **animiertes GIF-Icon** hochladen
- 📷 **Foto → Icon:** Bild aus der Galerie zuschneiden, auf 8×8 verkleinern und hochladen
- 🖼️ **Icons:** gespeicherte Icons mit **Vorschau** ansehen und **auf der Uhr anzeigen**,
  **LaMetric-Galerie direkt in der App durchsuchen** und per Tipp auf die Uhr laden
  (PNG wird automatisch zu GIF gewandelt), Speicherbelegung

### Einstellungen & System
- ⚙️ **Alle Einstellungen** mit verständlichen Texten, Reglern, Farbwählern und **Suche**
- 🛠️ **System-/Hardware-Konfiguration** (WLAN, MQTT, Zeit, Panel, GPIO … inkl. Passwörter)
- 💾 **Backup & Wiederherstellen** (alle Einstellungen + System als JSON)
- 🔄 **Neustart / Werksreset**
- ⬆️ **Firmware-Update:** zeigt die Version der Uhr und das neueste AWTRIX-NG-Release, lädt das
  passende Image (`.bin`/`.awup`) und installiert es per `POST /update`

### Mehrere Uhren & Android-Extras
- 🟢 **Status-Übersicht** auf der Startseite: online/offline, WLAN-Signal, Laufzeit, Firmware
- 🎛️ **Alle Uhren gleichzeitig:** an/aus, Helligkeit, Moodlight, Text, Favoriten
- 🏠 **Home-Screen-Widget:** Anzeige an/aus, Helligkeit −/+, nächste App, zwei Favoriten
- 🧩 **Schnellkacheln** in der Statusleiste: Anzeige an/aus, Favorit, nächste App
- 📤 **Teilen an die Uhr:** in jeder App Text teilen → „Awtrix NG“
- 🔔 **Handy-Benachrichtigungen weiterleiten** (pro App wählbar, optional ohne Nachrichtentext)
- ❤️ **Gesundheitswerte aus Health Connect:** Blutzucker (mg/dl oder mmol/l, farbig nach
  Zielbereich), Puls, Ruhepuls, Schritte, Kalorien, Gewicht, Blutdruck, SpO₂, Temperatur,
  Schlaf – frei auswählbar, jeder Wert als eigene App auf der Uhr, alle 5–60 min auch im
  Hintergrund (Werte gehen nur übers WLAN an die Uhr)
- 🔄 **Updates in der App:** beim Start prüft die App auf eine neue Version, lädt sie auf
  Wunsch herunter und öffnet den Installer (einmalig „Unbekannte Apps installieren“ erlauben);
  manuell über **Hilfe → Nach Updates suchen**
- ⏰ **Zeitpläne:** z. B. nachts dunkler, morgens Text – ausgeführt vom Handy, solange es im WLAN ist

### App selbst
- 🌗 **Hell-/Dunkel-/Systemdesign**, responsive (Handy & Tablet)
- 📺 **Live-Vorschau** des Displays (~30 fps)
- ❓ **Hilfe**-Dialog, Versionsanzeige, Verweis auf verwandte Projekte

---

## 📥 Installieren

Es ist **kein** Android-Studio/Flutter nötig – die APK wird von GitHub automatisch gebaut
und mit einem **festen Schlüssel signiert**, sodass **Updates sauber durchlaufen**.

### Automatische Updates via Obtainium (empfohlen)
[Obtainium](https://github.com/ImranR98/Obtainium) installiert die App direkt aus diesem
Repo und **hält sie automatisch aktuell** – ohne Google Play, ohne Konto.

1. **Obtainium** installieren (aus dem [Release](https://github.com/ImranR98/Obtainium/releases) oder F-Droid).
2. **„App hinzufügen"** → diese URL einfügen:
   ```
   https://github.com/x1marc/Awtrix-NG-Android-App
   ```
3. Installieren. Neue Builds werden automatisch als Update angeboten.

### Manuell
Unter [**Releases**](../../releases/latest) die `app-release.apk` laden, auf dem Handy öffnen,
**„Installieren aus unbekannter Quelle" erlauben**, installieren.

> **Hinweis:** Alle Versionen sind mit demselben Schlüssel signiert. Falls du noch eine
> ältere, anders signierte Version drauf hast, **einmalig deinstallieren** und neu installieren –
> danach laufen Updates automatisch.

### „Die App wurde zum Schutz deines Geräts blockiert" (Google Play Protect)
Die App kommt nicht aus dem Play Store und darf für die **Weiterleitung von
Benachrichtigungen** auf Benachrichtigungen zugreifen. Play Protect blockiert solche Apps
deshalb teilweise, auch bei Updates über Obtainium. So klappt die Installation trotzdem:

1. Erscheint beim Blockieren **„Weitere Details"**, dort **„Trotzdem installieren"** wählen.
2. Gibt es die Option nicht: **Play Store** öffnen → oben rechts auf das **Profilbild** →
   **Play Protect** → **Zahnrad** → **„Apps mit Play Protect scannen"** ausschalten.
3. App installieren bzw. das Update einspielen.
4. **„Apps mit Play Protect scannen" sofort wieder einschalten.**

Der Quellcode liegt komplett offen in diesem Repo. Die App spricht nur mit deinen Uhren
im lokalen Netz und mit GitHub bzw. LaMetric (Icons, Firmware).

---

## 🚀 Benutzen
1. App öffnen → **„Uhr suchen"** (findet Uhren im WLAN) **oder** oben **+** für IP/Hostname
   (z. B. `192.168.1.50` oder `awtrixng-a1b2c3.local`).
2. Verlangt die Uhr einen Login: in der Liste auf **✏️** → Benutzer/Passwort eintragen.
3. Uhr antippen → steuern, Apps, Icons, Einstellungen, System.

## ✅ Voraussetzungen
- Uhr mit **AWTRIX-NG-Firmware** (nicht AWTRIX 3)
- **Android 8** oder neuer
- Handy + Uhr im **gleichen lokalen Netzwerk**
- HTTP-API der Uhr erreichbar (Standard: Port 80)

---

## 🧱 Technik
- **Flutter** (Dart); Abhängigkeiten: `http`, `image`, `image_picker`, `shared_preferences`, `url_launcher`;
  nativer Android-Teil (Widget, Kacheln, Teilen, Weiterleitung, Zeitpläne) in Kotlin unter
  [`android_overrides/`](android_overrides)
- Discovery: `dart:io` `RawDatagramSocket` (UDP-Broadcast an `:4210`, Antwort auf `:4211`)
- Der komplette App-Code liegt in [`lib/`](lib); das Android-Projektgerüst wird im
  CI-Build per `flutter create` erzeugt (siehe [`.github/workflows/build-apk.yml`](.github/workflows/build-apk.yml)).
- **Signatur:** Die CI signiert jede APK nach dem Build mit einem festen Keystore
  (GitHub-Secrets), damit Updates stabil bleiben.

### Selbst bauen
Kein lokales SDK nötig – Push auf `main` löst den Build aus. Lokal (mit Flutter):
```bash
flutter create --platforms=android --project-name awtrix_ng_remote --org com.x1marc .
git checkout -- pubspec.yaml lib
flutter pub get
flutter build apk --release
```

---

## 🔗 Verwandte Projekte
- [ha-awtrix-ng-scripts](https://github.com/x1marc/ha-awtrix-ng-scripts) – Home-Assistant-Skripte für AWTRIX NG
- [ha-blueprints](https://github.com/x1marc/ha-blueprints) – u. a. „Sensor → AWTRIX NG App"

## 📄 Lizenz
MIT
