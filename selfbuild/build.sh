#!/usr/bin/env bash
# Compila Tasks.org per macOS (build "release") con la sync sbloccata.
#
#   selfbuild/build.sh            -> crea selfbuild/dist/Tasks.org.app + .zip
#   selfbuild/build.sh --install  -> come sopra e installa in /Applications
#
# La patch selfbuild/unlock-pro.patch viene applicata solo durante la build
# e poi rimossa: il branch resta identico a upstream + la cartella selfbuild/,
# così gli aggiornamenti da upstream non generano mai conflitti.
source "$(dirname "$0")/lib.sh"
cd "$REPO_ROOT"

INSTALL=0
for arg in "$@"; do
    case "$arg" in
        --install) INSTALL=1 ;;
        *) die "opzione sconosciuta: $arg" ;;
    esac
done

JAVA_HOME="$(java_home)" || die "JDK mancante: esegui selfbuild/setup.sh"
export JAVA_HOME
[ -x "$CACHE/zig/bin/python" ] || die "zig mancante: esegui selfbuild/setup.sh"

# --- 1. Librerie native SQLite (richieste da upstream per le build release) ---
natives_key="$(/usr/bin/shasum -a 256 composeApp/build-sqlite-natives.sh | cut -c1-12)"
NATIVES="$CACHE/sqlite-natives-$natives_key"
if [ ! -d "$NATIVES/natives" ]; then
    c_info "Compilo le librerie native SQLite (solo la prima volta o quando cambiano)"
    rm -rf "$NATIVES"
    PATH="$CACHE/shim:$PATH" ZIG="$CACHE/zig/bin/python -m ziglang" \
        composeApp/build-sqlite-natives.sh "$NATIVES"
fi
c_ok "native SQLite: $NATIVES"

# --- 2. Patch temporanea ------------------------------------------------------
revert_patch() { git apply -R "$PATCH_FILE" 2>/dev/null && c_info "patch rimossa (working tree pulito)"; }
if git apply -R --check "$PATCH_FILE" 2>/dev/null; then
    c_warn "patch già applicata (build precedente interrotta?)"
else
    git apply --check "$PATCH_FILE" 2>/dev/null || die "la patch non si applica più: upstream ha modificato
  kmp/src/commonMain/kotlin/org/tasks/billing/DebugPro.kt
Apri il file, fai in modo che il ramo 'else' restituisca flowOf(true), poi rigenera la patch con:
  git diff > selfbuild/unlock-pro.patch && git checkout -- kmp/src/commonMain/kotlin/org/tasks/billing/DebugPro.kt"
    git apply "$PATCH_FILE"
fi
trap revert_patch EXIT
c_ok "patch unlock-pro applicata"

# --- 3. Build -----------------------------------------------------------------
version="$(git describe --tags --always)"
c_info "Build di Tasks.org $version (può richiedere qualche minuto)"
rm -rf composeApp/build/compose/binaries/main/app
./gradlew :composeApp:createDistributable -Prelease -PsqliteNatives="$NATIVES" --warning-mode=none

built="$(find composeApp/build/compose/binaries/main/app -maxdepth 1 -name '*.app' | head -1)"
[ -d "$built" ] || die "app non trovata dopo la build"

DIST="$REPO_ROOT/selfbuild/dist"
rm -rf "$DIST"; mkdir -p "$DIST"
ditto "$built" "$DIST/$APP_NAME"

# Ritocchi al bundle (senza toccare i file di upstream): identificativo, nome e icona.
plist="$DIST/$APP_NAME/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier org.tasks.selfbuild" "$plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleName Tasks.org" "$plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleDisplayName string Tasks.org" "$plist" 2>/dev/null \
    || /usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName Tasks.org" "$plist"
/usr/libexec/PlistBuddy -c "Set :LSApplicationCategoryType public.app-category.productivity" "$plist"
icon_png="$REPO_ROOT/graphics/icon.png"
icns="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIconFile' "$plist")"
if [ -f "$icon_png" ] && [ -n "$icns" ]; then
    iconset="$(mktemp -d)/tasks.iconset"; mkdir -p "$iconset"
    for s in 16 32 128 256 512; do
        sips -z $s $s "$icon_png" --out "$iconset/icon_${s}x${s}.png" >/dev/null
        sips -z $((s*2)) $((s*2)) "$icon_png" --out "$iconset/icon_${s}x${s}@2x.png" >/dev/null
    done
    iconutil -c icns "$iconset" -o "$DIST/$APP_NAME/Contents/Resources/$icns" \
        || c_warn "icona non generata (uso quella predefinita)"
    rm -rf "$(dirname "$iconset")"
fi

# Firma ad-hoc dell'intero bundle (necessaria su Apple Silicon dopo le modifiche).
codesign --force --deep --sign - "$DIST/$APP_NAME" 2>/dev/null
zip="$DIST/Tasks.org-$version-macos-$(uname -m).zip"
ditto -c -k --keepParent "$DIST/$APP_NAME" "$zip"
c_ok "app: $DIST/$APP_NAME"
c_ok "zip (per un altro Mac): $zip"

# --- 4. Installazione ---------------------------------------------------------
if [ "$INSTALL" = 1 ]; then
    if pgrep -f "$INSTALL_DIR/$APP_NAME/" >/dev/null; then
        c_info "Chiudo Tasks.org in esecuzione"
        pkill -f "$INSTALL_DIR/$APP_NAME/" || true
        for _ in 1 2 3 4 5 6 7 8 9 10; do pgrep -f "$INSTALL_DIR/$APP_NAME/" >/dev/null || break; sleep 1; done
    fi
    rm -rf "${INSTALL_DIR:?}/$APP_NAME"
    ditto "$DIST/$APP_NAME" "$INSTALL_DIR/$APP_NAME"
    xattr -dr com.apple.quarantine "$INSTALL_DIR/$APP_NAME" 2>/dev/null || true
    c_ok "installata in $INSTALL_DIR/$APP_NAME"
fi
