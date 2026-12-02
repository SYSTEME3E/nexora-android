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

# 3) Splash Android 12+ : fond blanc, sans icone (le splash Nexora blanc du site prend le relais)
python3 - "$AND" <<'PY' || echo "Avertissement : splash natif non modifie (sans gravite)"
import os, re, sys
res = os.path.join(sys.argv[1], "app", "src", "main", "res")
styles = os.path.join(res, "values", "styles.xml")
if os.path.isfile(styles):
    s = open(styles, encoding="utf-8").read()
    m = re.search(r'(<style\s+name="AppTheme\.NoActionBarLaunch"[^>]*parent="Theme\.SplashScreen"[^>]*>)(.*?)(</style>)', s, re.S)
    if m and "windowSplashScreenBackground" not in m.group(2):
        add = '\n        <item name="windowSplashScreenBackground">#FFFFFF</item>\n        <item name="windowSplashScreenAnimatedIcon">@drawable/splash_empty</item>\n    '
        s = s[:m.end(2)] + add + s[m.end(2):]
        open(styles, "w", encoding="utf-8").write(s)
        d = os.path.join(res, "drawable")
        os.makedirs(d, exist_ok=True)
        open(os.path.join(d, "splash_empty.xml"), "w", encoding="utf-8").write(
            '<?xml version="1.0" encoding="utf-8"?>\n<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">\n    <solid android:color="#00000000" />\n    <size android:width="1dp" android:height="1dp" />\n</shape>\n')
        print("Splash natif : fond blanc, sans icone")
    else:
        print("Splash natif : theme non trouve ou deja modifie")
PY
