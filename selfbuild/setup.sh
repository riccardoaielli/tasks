#!/usr/bin/env bash
# Configurazione una tantum (su questo Mac o su un altro Mac).
#  - scarica JDK 25 (Temurin) e zig (virtualenv) in ~/Library/Caches/tasks-selfbuild
#  - imposta identità git PERSONALE solo per questo repo
#  - configura i remote: origin = tuo fork, upstream = tasks/tasks (push disabilitato)
#  - installa un hook pre-push che blocca push con identità/remote sbagliati
source "$(dirname "$0")/lib.sh"
cd "$REPO_ROOT"

c_info "Strumenti di build"
command -v python3 >/dev/null 2>&1 || die "python3 non trovato (installa Xcode Command Line Tools: xcode-select --install)"
java_home >/dev/null || { c_info "Scarico Eclipse Temurin JDK 25 in $CACHE/jdk"; install_temurin; }
c_ok "JDK: $("$(java_home)/bin/java" -version 2>&1 | head -1)"
if ! "$CACHE/zig/bin/python" -m ziglang version 2>/dev/null | grep -qx "$ZIG_VERSION"; then
    c_info "Installo zig $ZIG_VERSION in $CACHE/zig"
    mkdir -p "$CACHE"
    python3 -m venv "$CACHE/zig"
    "$CACHE/zig/bin/pip" install -q "ziglang==$ZIG_VERSION"
fi
c_ok "zig $("$CACHE/zig/bin/python" -m ziglang version)"
# Il sha256sum di macOS non supporta 'sha256sum -c' da stdin come richiesto da scripts/fetch.
mkdir -p "$CACHE/shim"
printf '#!/bin/sh\nexec /usr/bin/shasum -a 256 "$@"\n' > "$CACHE/shim/sha256sum"
chmod +x "$CACHE/shim/sha256sum"

c_info "Identità git (solo per questo repo)"
git config --local user.name "$GIT_NAME"
git config --local user.email "$GIT_EMAIL"
git config --local user.useConfigOnly true
# Credenziali github.com SOLO tramite gh (account personale), ignorando
# eventuali credential helper globali (es. Git Credential Manager aziendale).
git config --local --unset-all credential.helper 2>/dev/null || true
git config --local --add credential.helper ""
git config --local --add credential.helper '!gh auth git-credential'
git config --local credential.https://github.com.username "$GH_USER"
c_ok "$GIT_NAME <$GIT_EMAIL>"

c_info "Remote"
if git remote get-url upstream >/dev/null 2>&1; then
    git remote set-url upstream "$UPSTREAM_URL"
else
    git remote add upstream "$UPSTREAM_URL"
fi
git remote set-url --push upstream DISABLED_no_push_to_upstream
if git remote get-url origin >/dev/null 2>&1; then
    git remote set-url origin "$FORK_URL"
else
    git remote add origin "$FORK_URL"
fi
git remote -v | sed 's/^/    /'

c_info "Hook pre-push di sicurezza"
hook="$(git rev-parse --git-path hooks)/pre-push"
cp "$REPO_ROOT/selfbuild/pre-push-hook.sh" "$hook"
chmod +x "$hook"
c_ok "installato in $hook"

c_info "Account GitHub CLI"
check_gh_account
c_ok "gh su github.com = $GH_USER"

c_ok "Setup completato. Ora: selfbuild/update.sh"
