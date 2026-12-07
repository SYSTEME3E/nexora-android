#!/usr/bin/env bash
# native-tweaks.sh - execute apres "cap add/sync android", avant la compilation.
set -euo pipefail
APPDIR="$(cd "$(dirname "$0")/.." && pwd)"
AND="$APPDIR/android"
[ -d "$AND/app" ] || { echo "ERREUR : projet Android introuvable ($AND). Ce script doit tourner apres cap add/sync android."; exit 1; }
CODE="${NEXORA_VERSION_CODE:-1}"
NAME="${NEXORA_VERSION_NAME:-1.0.$CODE}"

# 1) Version de l'application (affichee dans le splash, comparee par la mise a jour automatique)
GRADLE="$AND/app/build.gradle"
sed -i -E "s/versionCode( =)? [0-9]+/versionCode $CODE/; s/versionName( =)? \"[^\"]*\"/versionName \"$NAME\"/" "$GRADLE"
grep -q "versionCode $CODE" "$GRADLE" || { echo "ERREUR : versionCode non modifie dans $GRADLE"; exit 1; }
grep -q "versionName \"$NAME\"" "$GRADLE" || { echo "ERREUR : versionName non modifie dans $GRADLE"; exit 1; }
echo "Version : $NAME (code $CODE)"

# 2) Permission d'installer un APK (mise a jour depuis l'application)
MAN="$AND/app/src/main/AndroidManifest.xml"
if ! grep -q REQUEST_INSTALL_PACKAGES "$MAN"; then
  sed -i 's#<application#<uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES" />\n    <application#' "$MAN"
fi
grep -q REQUEST_INSTALL_PACKAGES "$MAN" || { echo "ERREUR : permission non ajoutee"; exit 1; }

# 3) Splash natif : fond blanc + logo Nexora plus grand (image carree android-app/assets/splash-logo.png)
RES0="$AND/app/src/main/res"
mkdir -p "$RES0/drawable-nodpi" "$RES0/drawable"
if [ -f "$APPDIR/assets/splash-logo.png" ]; then
  cp "$APPDIR/assets/splash-logo.png" "$RES0/drawable-nodpi/splash_logo.png"
  SPLASH_ICON="@drawable/splash_logo"
else
  echo "Avertissement : assets/splash-logo.png absent, splash natif sans logo"
  cat > "$RES0/drawable/splash_logo.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#00000000" />
    <size android:width="1dp" android:height="1dp" />
</shape>
XML
  SPLASH_ICON="@drawable/splash_logo"
fi
python3 - "$AND" "$SPLASH_ICON" <<'PY'
import os, re, sys
res = os.path.join(sys.argv[1], "app", "src", "main", "res")
icon = sys.argv[2]
styles = os.path.join(res, "values", "styles.xml")
s = open(styles, encoding="utf-8").read()
m = re.search(r'(<style\s+name="AppTheme\.NoActionBarLaunch"[^>]*>)(.*?)(</style>)', s, re.S)
if not m:
    print("ERREUR : theme AppTheme.NoActionBarLaunch introuvable dans styles.xml"); print(s); sys.exit(1)
body = re.sub(r'\s*<item name="windowSplashScreen[A-Za-z]*">[^<]*</item>', '', m.group(2))
add = ('\n        <item name="windowSplashScreenBackground">#FFFFFF</item>'
       '\n        <item name="windowSplashScreenAnimatedIcon">%s</item>\n    ') % icon
s = s[:m.start(2)] + body.rstrip() + add + s[m.end(2):]
open(styles, "w", encoding="utf-8").write(s)
print("Splash natif : fond blanc + logo", icon)
PY

# 3b) Splash "classique" : supprime l'image drawable/splash.png (petit logo flou) et la remplace par un fond blanc pur.
#     Ce bloc doit s'executer APRES prepare-assets.sh, sinon l'image est regeneree.
find "$RES0" -type f \( -name "splash.png" -o -name "splash.jpg" -o -name "splash.webp" \) -print -delete || true
mkdir -p "$RES0/drawable"
cat > "$RES0/drawable/splash.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#FFFFFF" />
</shape>
XML
if find "$RES0" -type f -name "splash.png" | grep -q .; then echo "ERREUR : splash.png encore present"; exit 1; fi
echo "Splash classique : fond blanc pur, sans image"

# 4) Plus d'ecran de demarrage natif (rt49) : le site affiche lui-meme l'ecran qui tourne.
#    MainActivity reste minimale (affichage bord a bord uniquement).
MAIN=$(find "$AND/app/src/main/java" -name MainActivity.java 2>/dev/null | head -1)
if [ -n "$MAIN" ]; then
  PKG=$(grep -m1 -E "^package " "$MAIN" | sed -E "s/^package ([^;]+);.*/\1/")
  cat > "$MAIN" <<'JAVA'
package __PKG__;

import android.os.Bundle;
import androidx.activity.EdgeToEdge;
import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        EdgeToEdge.enable(this);
    }
}
JAVA
  sed -i "s/__PKG__/$PKG/" "$MAIN"
  echo "MainActivity : minimale, sans ecran natif ($PKG)"
else
  echo "Avertissement : MainActivity.java introuvable"
fi

# 5) Notifications push natives (Firebase Cloud Messaging, projet nexora-8fb3b)
GS="$APPDIR/google-services.json"
[ -f "$GS" ] || { echo "ERREUR : $GS introuvable (fichier google-services.json du projet Firebase)"; exit 1; }
cp "$GS" "$AND/app/google-services.json"
grep -q "google-services" "$AND/build.gradle" || { echo "ERREUR : classpath google-services absent de android/build.gradle"; exit 1; }
grep -q "google-services" "$AND/app/build.gradle" || { echo "ERREUR : plugin google-services absent de android/app/build.gradle"; exit 1; }
echo "Firebase : google-services.json installe"

# Permission d'afficher des notifications (Android 13+)
if ! grep -q POST_NOTIFICATIONS "$MAN"; then
  sed -i 's#<application#<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />\n    <application#' "$MAN"
fi
grep -q POST_NOTIFICATIONS "$MAN" || { echo "ERREUR : permission POST_NOTIFICATIONS non ajoutee"; exit 1; }

# Icone (blanche, forme "N"), couleur et canal par defaut des notifications
RES="$AND/app/src/main/res"
mkdir -p "$RES/drawable" "$RES/values"
cat > "$RES/drawable/ic_stat_nexora.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="M6,18V6h2.2l7.6,9.1V6H18v12h-2.2L8.2,8.9V18Z" />
</vector>
XML
cat > "$RES/values/nexora_push.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="nexora_notif">#305CDE</color>
</resources>
XML
if ! grep -q default_notification_channel_id "$MAN"; then
  sed -i 's#</application>#    <meta-data android:name="com.google.firebase.messaging.default_notification_icon" android:resource="@drawable/ic_stat_nexora" />\n        <meta-data android:name="com.google.firebase.messaging.default_notification_color" android:resource="@color/nexora_notif" />\n        <meta-data android:name="com.google.firebase.messaging.default_notification_channel_id" android:value="nexora_default" />\n    </application>#' "$MAN"
fi
grep -q default_notification_channel_id "$MAN" || { echo "ERREUR : meta-data Firebase non ajoutees"; exit 1; }
echo "Notifications natives : permission, icone et canal par defaut configures"
