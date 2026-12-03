# shellcheck shell=bash
# Funzioni e impostazioni condivise dagli script in selfbuild/.
# Viene incluso con `source`, non va eseguito direttamente.

set -euo pipefail

# --- Identità GitHub PERSONALE (mai l'account aziendale) -------------------
GH_USER="riccardoaielli"
GIT_NAME="Riccardo Aielli"
GIT_EMAIL="riccardoluigi.aielli@mail.polimi.it"
FORK_URL="https://github.com/${GH_USER}/tasks.git"
UPSTREAM_URL="https://github.com/tasks/tasks.git"
BRANCH="selfbuild"

# --- Percorsi --------------------------------------------------------------
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CACHE="${TASKS_SELFBUILD_CACHE:-$HOME/Library/Caches/tasks-selfbuild}"
ZIG_VERSION="0.16.0"
PATCH_FILE="$REPO_ROOT/selfbuild/unlock-pro.patch"
APP_NAME="Tasks.org.app"
INSTALL_DIR="/Applications"

c_info() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
c_ok()   { printf '\033[1;32m ok\033[0m %s\n' "$*"; }
c_warn() { printf '\033[1;33m !!\033[0m %s\n' "$*" >&2; }
die()    { printf '\033[1;31mERRORE:\033[0m %s\n' "$*" >&2; exit 1; }

# JDK 25 Eclipse Temurin (Compose Desktop rifiuta il JDK di Homebrew per il packaging).
# Installato come tarball nella cache: niente sudo, niente modifiche di sistema.
java_home() {
    local h="$CACHE/jdk/Contents/Home"
    [ -x "$h/bin/jpackage" ] && { echo "$h"; return; }
    return 1
}

install_temurin() {
    local arch meta link sum tgz
    case "$(uname -m)" in arm64) arch=aarch64 ;; x86_64) arch=x64 ;; *) die "architettura non supportata" ;; esac
    meta="$(curl -fsSL "https://api.adoptium.net/v3/assets/latest/25/hotspot?os=mac&architecture=$arch&image_type=jdk&vendor=eclipse")"
    link="$(python3 -I -c 'import json,sys; print(json.load(sys.stdin)[0]["binary"]["package"]["link"])' <<<"$meta")"
    sum="$(python3 -I -c 'import json,sys; print(json.load(sys.stdin)[0]["binary"]["package"]["checksum"])' <<<"$meta")"
    case "$link" in https://github.com/adoptium/*) ;; *) die "URL JDK inatteso: $link" ;; esac
    tgz="$CACHE/temurin.tar.gz"
    mkdir -p "$CACHE"
    curl -fsSL --retry 3 -o "$tgz" "$link"
    echo "$sum  $tgz" | /usr/bin/shasum -a 256 -c - >/dev/null || die "checksum JDK non valido"
    rm -rf "$CACHE/jdk" "$CACHE/jdk.tmp"
    mkdir -p "$CACHE/jdk.tmp"
    tar -xzf "$tgz" -C "$CACHE/jdk.tmp" --strip-components 1
    mv "$CACHE/jdk.tmp" "$CACHE/jdk"
    rm -f "$tgz"
}

# Verifica che il repo locale punti SOLO all'account personale.
check_identity() {
    cd "$REPO_ROOT"
    local email origin
    email="$(git config --local user.email || true)"
    [ "$email" = "$GIT_EMAIL" ] || die "git user.email locale è '$email', atteso '$GIT_EMAIL'. Esegui selfbuild/setup.sh"
    origin="$(git remote get-url origin 2>/dev/null || true)"
    [ "$origin" = "$FORK_URL" ] || die "remote origin è '$origin', atteso '$FORK_URL'. Esegui selfbuild/setup.sh"
    [ "$(git remote get-url --push upstream 2>/dev/null)" = "DISABLED_no_push_to_upstream" ] \
        || die "il push verso upstream non è disabilitato. Esegui selfbuild/setup.sh"
}

# Verifica che gh, per github.com, sia loggato con l'account personale.
check_gh_account() {
    command -v gh >/dev/null 2>&1 || die "GitHub CLI (gh) non installata: brew install gh"
    local login
    login="$(gh api --hostname github.com user --jq .login 2>/dev/null || true)"
    [ "$login" = "$GH_USER" ] || die "gh su github.com è loggato come '${login:-nessuno}', atteso '$GH_USER'. Esegui: gh auth login --hostname github.com (oppure gh auth switch --hostname github.com --user $GH_USER)"
}
