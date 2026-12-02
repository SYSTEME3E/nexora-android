# Nexora Africa - application Android

Enveloppe Android (Capacitor) du site https://appnexoraa.com : l'appli ouvre le site en ligne.
Chaque mise à jour du site apparaît dans l'appli sans refaire l'APK.

Fabrication : GitHub > Actions > « Application Android (APK) » > Run workflow.
Secrets requis (Settings > Secrets and variables > Actions) :
- ANDROID_KEYSTORE_BASE64 : la clé de signature encodée en base64
- ANDROID_KEYSTORE_PASSWORD : son mot de passe (alias de la clé : nexora)

Téléchargement : Releases > NexoraAfrica.apk
