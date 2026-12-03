#!/usr/bin/env bash
# Hook pre-push installato da selfbuild/setup.sh.
# Blocca qualsiasi push che non vada al fork personale o che contenga
# commit firmati con un'email diversa da quella personale.
set -euo pipefail

ALLOWED_URL="https://github.com/riccardoaielli/tasks.git"
ALLOWED_EMAIL="riccardoluigi.aielli@mail.polimi.it"
url="$2"

if [ "$url" != "$ALLOWED_URL" ]; then
    echo "pre-push: push verso '$url' BLOCCATO (consentito solo $ALLOWED_URL)" >&2
    exit 1
fi
if [ "$(git config user.email)" != "$ALLOWED_EMAIL" ]; then
    echo "pre-push: user.email è '$(git config user.email)', atteso $ALLOWED_EMAIL" >&2
    exit 1
fi

zero=0000000000000000000000000000000000000000
while read -r _local_ref local_sha _remote_ref remote_sha; do
    [ "$local_sha" = "$zero" ] && continue
    if [ "$remote_sha" = "$zero" ]; then
        range="$local_sha --not --remotes=origin --remotes=upstream"
    else
        range="$remote_sha..$local_sha"
    fi
    # Solo i commit creati qui (non quelli già presenti su upstream).
    # shellcheck disable=SC2086
    bad="$(git log --format='%h %ae %ce' $range --not --remotes=upstream \
        | awk -v ok="$ALLOWED_EMAIL" '$2 != ok || $3 != ok' || true)"
    if [ -n "$bad" ]; then
        echo "pre-push: commit con email non personale, push BLOCCATO:" >&2
        echo "$bad" >&2
        exit 1
    fi
done
exit 0
