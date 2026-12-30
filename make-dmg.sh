#!/usr/bin/env bash
set -euo pipefail

# --- Configuration ---
APP_NAME="Valentine"
VERSION="1.6"
APP_PATH="${1:-$HOME/Desktop/Valentine-Release/${APP_NAME}.app}"
VOL_NAME="${APP_NAME} ${VERSION}"
DMG_FINAL="$HOME/Desktop/${APP_NAME}-${VERSION}.dmg"

# Mise en page Finder
WIN_X=200
WIN_Y=180
WIN_W=540
WIN_H=320
ICON_SIZE=112
APP_POS_X=150
APP_POS_Y=150
APPS_POS_X=390
APPS_POS_Y=150

# --- Optionnel : Signature & Notarisation Apple ---
# Laisse vide pour ignorer la signature/notarisation
SIGN_IDENTITY=""          # ex: "Developer ID Application: David Noirat (XXXXXXXXXX)"
NOTARY_PROFILE=""         # profil créé via : xcrun notarytool store-credentials "valentine-notary" ...

# --- Vérifications ---
if [[ ! -d "$APP_PATH" ]]; then
  echo "Erreur : ${APP_PATH} introuvable."
  echo "Usage : ./make-dmg.sh /chemin/vers/Valentine.app"
  exit 1
fi

WORK_DIR="$(mktemp -d)"
STAGE_DIR="${WORK_DIR}/stage"
DMG_RW="${WORK_DIR}/${APP_NAME}-rw.dmg"

cleanup() {
  if [[ -d "/Volumes/${VOL_NAME}" ]]; then
    hdiutil detach "/Volumes/${VOL_NAME}" -quiet || true
  fi
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT

echo "1/4 Préparation du contenu..."
mkdir -p "$STAGE_DIR"
cp -R "$APP_PATH" "${STAGE_DIR}/${APP_NAME}.app"
ln -s /Applications "${STAGE_DIR}/Applications"

echo "2/4 Création de l'image disque temporaire..."
hdiutil create \
  -volname "$VOL_NAME" \
  -srcfolder "$STAGE_DIR" \
  -ov -format UDRW \
  "$DMG_RW" >/dev/null

echo "3/4 Disposition de la fenêtre Finder..."
DEVICE=$(hdiutil attach -readwrite -noverify -noautoopen "$DMG_RW" | awk '/\/Volumes\// {print $1; exit}')
sleep 1

osascript <<EOF
tell application "Finder"
    tell disk "${VOL_NAME}"
        open
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set the bounds of container window to {${WIN_X}, ${WIN_Y}, $((WIN_X + WIN_W)), $((WIN_Y + WIN_H))}
        set viewOptions to the icon view options of container window
        set arrangement of viewOptions to not arranged
        set icon size of viewOptions to ${ICON_SIZE}
        set position of item "${APP_NAME}.app" of container window to {${APP_POS_X}, ${APP_POS_Y}}
        set position of item "Applications" of container window to {${APPS_POS_X}, ${APPS_POS_Y}}
        close
        open
        update without registering applications
        delay 2
    end tell
end tell
EOF

sync
hdiutil detach "$DEVICE" -quiet

echo "4/4 Compression du DMG final..."
rm -f "$DMG_FINAL"
hdiutil convert "$DMG_RW" -format UDZO -imagekey zlib-level=9 -o "$DMG_FINAL" >/dev/null

# --- Signature & Notarisation (si configuré) ---
if [[ -n "$SIGN_IDENTITY" ]]; then
  echo "Signature du DMG..."
  codesign --force --sign "$SIGN_IDENTITY" --timestamp "$DMG_FINAL"
fi

if [[ -n "$NOTARY_PROFILE" ]]; then
  echo "Envoi pour notarisation Apple (peut prendre quelques minutes)..."
  xcrun notarytool submit "$DMG_FINAL" --keychain-profile "$NOTARY_PROFILE" --wait
  echo "Agrafage du ticket de notarisation..."
  xcrun stapler staple "$DMG_FINAL"
fi

echo "Terminé : ${DMG_FINAL}"