#!/usr/bin/env bash
# Aggiorna alla nuova versione di Tasks.org, ricompila e reinstalla.
#
#   selfbuild/update.sh              -> ultima release stabile (es. 15.15.0)
#   selfbuild/update.sh 15.15.0-beta01 -> un tag specifico (anche beta)
#   selfbuild/update.sh --main       -> ultimo commit di upstream/main (sviluppo)
#   selfbuild/update.sh --no-push    -> non sincronizza il fork su GitHub
#   selfbuild/update.sh --no-install -> compila ma non installa in /Applications
#
# Funzionamento: il branch 'selfbuild' = codice upstream + sola cartella selfbuild/.
# L'aggiornamento è un semplice `git merge` del tag upstream: dato che non
# tocchiamo file di upstream, il merge non va mai in conflitto.
source "$(dirname "$0")/lib.sh"
cd "$REPO_ROOT"

TARGET="" PUSH=1 INSTALL=1
for arg in "$@"; do
    case "$arg" in
        --main) TARGET="upstream/main" ;;
        --no-push) PUSH=0 ;;
        --no-install) INSTALL=0 ;;
        -*) die "opzione sconosciuta: $arg" ;;
        *) TARGET="$arg" ;;
    esac
done

check_identity
[ "$(git branch --show-current)" = "$BRANCH" ] || die "sei sul branch '$(git branch --show-current)', passa a '$BRANCH': git switch $BRANCH"
[ -z "$(git status --porcelain --untracked-files=no)" ] || die "ci sono modifiche non committate:
$(git status --short --untracked-files=no)"

c_info "Scarico le novità da upstream (tasks/tasks)"
git fetch --quiet --tags --force upstream
git fetch --quiet origin 2>/dev/null || true

if [ -z "$TARGET" ]; then
    TARGET="$(git tag -l --sort=-v:refname | grep -E '^[0-9]+\.[0-9]+(\.[0-9]+)?$' | head -1)"
    [ -n "$TARGET" ] || die "nessun tag di release trovato"
fi
git rev-parse --verify --quiet "$TARGET^{commit}" >/dev/null || die "riferimento '$TARGET' non trovato"

current="$(git describe --tags --abbrev=0 2>/dev/null || echo '?')"
if git merge-base --is-ancestor "$TARGET" HEAD; then
    c_ok "già aggiornato a $TARGET (versione attuale: $current)"
    if [ "$INSTALL" = 1 ] && [ ! -d "$INSTALL_DIR/$APP_NAME" ]; then
        c_info "app non installata: la compilo"
    else
        exit 0
    fi
else
    c_info "Aggiorno $current -> $TARGET"
    git merge --no-edit -m "Merge $TARGET da upstream" "$TARGET"
fi

if [ "$PUSH" = 1 ]; then
    check_gh_account
    c_info "Sincronizzo il fork $FORK_URL"
    # main del fork = specchio di upstream/main; selfbuild = upstream + selfbuild/
    git push --quiet origin "refs/remotes/upstream/main:refs/heads/main" \
        || c_warn "impossibile aggiornare main del fork (continuo)"
    git push --quiet origin "$BRANCH" || c_warn "push di $BRANCH fallito (continuo con la build)"
fi

if [ "$INSTALL" = 1 ]; then
    "$REPO_ROOT/selfbuild/build.sh" --install
else
    "$REPO_ROOT/selfbuild/build.sh"
fi
