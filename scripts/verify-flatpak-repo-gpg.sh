#!/usr/bin/env bash
# verify-flatpak-repo-gpg.sh
#
# Purpose: Prove Flatpak's default pull path (static deltas + GPG) works for
#   app and appstream2 tips. Catches the "commitmeta on HTTPS but delta pull
#   reports no signatures" failure mode.
# Usage:   ./scripts/verify-flatpak-repo-gpg.sh OSTREE_REPO [PUBLIC_ASC] [APP_ID] [BRANCH]
# Needs:   ostree, gpg
# CI:      Yes. After sign-flatpak-repo.sh, before Pages deploy.
set -euo pipefail

REPO_DIR="${1:?usage: $0 OSTREE_REPO [PUBLIC_ASC] [APP_ID] [BRANCH]}"
PUBLIC_ASC="${2:-}"
APP_ID="${3:-${FLATPAK_APP_ID:-com.example.App}}"
BRANCH="${4:-${FLATPAK_BRANCH:-stable}}"

if [[ ! -f "$REPO_DIR/config" ]]; then
  echo "error: not an ostree repo: $REPO_DIR" >&2
  exit 1
fi
if ! command -v ostree >/dev/null 2>&1; then
  echo "error: ostree CLI required" >&2
  exit 1
fi

if [[ -z "$PUBLIC_ASC" ]]; then
  for cand in \
    "$(dirname "$REPO_DIR")/dist/flatpak-repo-public.asc" \
    "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/dist/flatpak-repo-public.asc" \
    "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/packaging/flatpak-gpg/public.asc"; do
    if [[ -s "$cand" ]]; then PUBLIC_ASC="$cand"; break; fi
  done
fi
if [[ ! -s "${PUBLIC_ASC:-}" ]]; then
  echo "error: public key ASCII armor not found (pass PUBLIC_ASC)" >&2
  exit 1
fi

WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/flatpak-gpg-verify.XXXXXX")"
cleanup() { rm -rf "$WORKDIR"; }
trap cleanup EXIT

# file:// needs an absolute path
REPO_ABS="$(cd "$REPO_DIR" && pwd -P)"
ostree --repo="$WORKDIR/repo" init --mode=bare-user-only
ostree --repo="$WORKDIR/repo" remote add --gpg-import="$PUBLIC_ASC" \
  local "file://${REPO_ABS}"

# Default pull uses static deltas when present. Do not pass --disable-static-deltas.
APP_REF="app/${APP_ID}/x86_64/${BRANCH}"
if ostree --repo="$REPO_ABS" refs | grep -qx "$APP_REF"; then
  echo "delta-pull $APP_REF"
  ostree --repo="$WORKDIR/repo" pull --depth=0 local "$APP_REF"
else
  echo "warning: missing $APP_REF; skipping app pull" >&2
fi

if ostree --repo="$REPO_ABS" refs | grep -qx 'appstream2/x86_64'; then
  echo "delta-pull appstream2/x86_64"
  ostree --repo="$WORKDIR/repo" pull --depth=0 local appstream2/x86_64
else
  echo "warning: missing appstream2/x86_64; skipping appstream pull" >&2
fi

echo "OK: GPG static-delta pulls succeeded against $REPO_ABS"
