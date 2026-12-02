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

# 4) Ecran de demarrage natif : blanc, Nexora (Nex noir / ora bleu) + version en noir gras, affiche des l'ouverture
#    et retire quand le site est charge (30 s maximum).
MAIN=$(find "$AND/app/src/main/java" -name MainActivity.java 2>/dev/null | head -1)
if [ -n "$MAIN" ]; then
  PKG=$(grep -m1 -E "^package " "$MAIN" | sed -E "s/^package ([^;]+);.*/\1/")
  cat > "$MAIN" <<'JAVA'
package __PKG__;

import android.graphics.Color;
import android.graphics.Typeface;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.SpannableString;
import android.text.Spanned;
import android.text.style.ForegroundColorSpan;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.webkit.WebView;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;
import androidx.activity.EdgeToEdge;
import androidx.core.view.WindowCompat;
import androidx.core.view.WindowInsetsControllerCompat;
import com.getcapacitor.BridgeActivity;

public class MainActivity extends BridgeActivity {

    private FrameLayout boot;
    private long startedAt;
    private final Handler handler = new Handler(Looper.getMainLooper());

    private final Runnable check = new Runnable() {
        @Override
        public void run() {
            if (boot == null) return;
            long elapsed = System.currentTimeMillis() - startedAt;
            boolean ready = false;
            try {
                WebView wv = getBridge().getWebView();
                String url = wv.getUrl();
                ready = url != null && !"about:blank".equals(url) && wv.getProgress() >= 100 && elapsed > 700;
            } catch (Exception e) {
                ready = false;
            }
            if (ready || elapsed > 30000) {
                hideBoot();
            } else {
                handler.postDelayed(this, 250);
            }
        }
    };

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        EdgeToEdge.enable(this);
        try {
            showBoot();
        } catch (Exception e) {
            boot = null;
        }
    }

    private void lightBars(boolean light) {
        try {
            WindowInsetsControllerCompat c = WindowCompat.getInsetsController(getWindow(), getWindow().getDecorView());
            c.setAppearanceLightStatusBars(light);
            c.setAppearanceLightNavigationBars(light);
        } catch (Exception e) {
            // sans importance
        }
    }

    private void showBoot() {
        String version = "";
        try {
            version = getPackageManager().getPackageInfo(getPackageName(), 0).versionName;
        } catch (Exception e) {
            version = "";
        }
        float d = getResources().getDisplayMetrics().density;

        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(Color.WHITE);
        root.setClickable(true);

        LinearLayout col = new LinearLayout(this);
        col.setOrientation(LinearLayout.VERTICAL);
        col.setGravity(Gravity.CENTER);

        TextView logo = new TextView(this);
        SpannableString s = new SpannableString("Nexora");
        s.setSpan(new ForegroundColorSpan(Color.BLACK), 0, 3, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        s.setSpan(new ForegroundColorSpan(Color.parseColor("#305CDE")), 3, 6, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE);
        logo.setText(s);
        logo.setTextSize(TypedValue.COMPLEX_UNIT_SP, 40);
        logo.setTypeface(Typeface.DEFAULT_BOLD);
        logo.setLetterSpacing(0.22f);
        logo.setGravity(Gravity.CENTER);
        col.addView(logo, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT));

        View spacer = new View(this);
        LinearLayout.LayoutParams sp = new LinearLayout.LayoutParams(1, (int) (110 * d));
        sp.topMargin = (int) (32 * d);
        col.addView(spacer, sp);

        TextView sub = new TextView(this);
        sub.setText("VOTRE ESPACE FINANCIER");
        sub.setTextSize(TypedValue.COMPLEX_UNIT_SP, 11);
        sub.setTextColor(Color.argb(97, 0, 0, 0));
        sub.setLetterSpacing(0.3f);
        sub.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams sl = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        sl.topMargin = (int) (28 * d);
        col.addView(sub, sl);

        root.addView(col, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));

        if (version != null && version.length() > 0) {
            TextView ver = new TextView(this);
            ver.setText("Nexora v." + version);
            ver.setTextSize(TypedValue.COMPLEX_UNIT_SP, 14);
            ver.setTypeface(Typeface.DEFAULT_BOLD);
            ver.setTextColor(Color.BLACK);
            FrameLayout.LayoutParams vl = new FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM | Gravity.END);
            vl.rightMargin = (int) (20 * d);
            vl.bottomMargin = (int) (64 * d);
            root.addView(ver, vl);
        }

        addContentView(root, new ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
        boot = root;
        lightBars(true);
        startedAt = System.currentTimeMillis();
        handler.postDelayed(check, 250);
    }

    private void hideBoot() {
        final FrameLayout b = boot;
        boot = null;
        if (b == null) return;
        lightBars(false);
        b.animate().alpha(0f).setDuration(250).withEndAction(new Runnable() {
            @Override
            public void run() {
                try {
                    ViewGroup p = (ViewGroup) b.getParent();
                    if (p != null) p.removeView(b);
                } catch (Exception e) {
                    // sans importance
                }
            }
        }).start();
    }
}
JAVA
  sed -i "s/__PKG__/$PKG/" "$MAIN"
  echo "MainActivity : ecran de demarrage natif ajoute ($PKG)"
else
  echo "Avertissement : MainActivity.java introuvable, ecran natif non ajoute"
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
