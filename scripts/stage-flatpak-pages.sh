#!/usr/bin/env bash
# stage-flatpak-pages.sh
#
# Purpose: Assemble a GitHub Pages site tree from a Flatpak ostree directory:
#   site/repo, .flatpakrepo, .flatpakref, optional GPGKey / public key,
#   index.html, .nojekyll.
# Usage:   ./scripts/stage-flatpak-pages.sh [OSTREE_REPO] [SITE_DIR]
# Needs:   bash; generate-flatpak-repo-index.sh beside this script.
# Env:     PAGES_OWNER, PAGES_REPO, FLATPAK_APP_ID, FLATPAK_APP_TITLE,
#          FLATPAK_BRANCH, FLATPAK_REMOTE_NAME, GPG_PUBLIC_KEY
#          (path to public.asc; also tries packaging/flatpak-gpg/public.asc
#          and dist/flatpak-repo-public.asc)
# CI:      Yes. Called from publish-flatpak-repo.yml after optional signing.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OSTREE_REPO="${1:-${ROOT}/repo}"
SITE_DIR="${2:-${ROOT}/site}"

OWNER="${PAGES_OWNER:-USER}"
REPO_NAME="${PAGES_REPO:-REPO}"
APP_ID="${FLATPAK_APP_ID:-com.example.App}"
APP_TITLE="${FLATPAK_APP_TITLE:-Example App}"
BRANCH="${FLATPAK_BRANCH:-stable}"
REMOTE_NAME="${FLATPAK_REMOTE_NAME:-$REPO_NAME}"

pages_root="https://${OWNER}.github.io/${REPO_NAME}/"
repo_url="${pages_root}repo/"

rm -rf "$SITE_DIR"
mkdir -p "$SITE_DIR"

if [[ -f "$OSTREE_REPO/config" ]]; then
  cp -a "$OSTREE_REPO" "$SITE_DIR/repo"
else
  echo "warning: no ostree config at $OSTREE_REPO; publishing empty repo/ shell" >&2
  mkdir -p "$SITE_DIR/repo"
fi

{
  echo "# Flatpak ostree refs @ $(date -u +%Y-%m-%dT%H:%MZ)"
  echo "# base: $repo_url"
  if command -v ostree >/dev/null 2>&1 && [[ -f "$SITE_DIR/repo/config" ]]; then
    ostree --repo="$SITE_DIR/repo" refs 2>/dev/null || true
  fi
  find "$SITE_DIR/repo/refs" -type f 2>/dev/null | sed "s|^$SITE_DIR/repo/||" | sort || true
} > "$SITE_DIR/repo/manifest.txt"

GPG_PUBLIC=""
for cand in \
  "${GPG_PUBLIC_KEY:-}" \
  "${ROOT}/dist/flatpak-repo-public.asc" \
  "${ROOT}/packaging/gpg/public.asc" \
  "${ROOT}/packaging/flatpak-gpg/public.asc"; do
  if [[ -n "$cand" && -s "$cand" ]]; then
    GPG_PUBLIC="$cand"
    break
  fi
done

GPG_KEY_LINE=""
if [[ -n "$GPG_PUBLIC" ]]; then
  # Flatpak expects base64 of the ASCII-armored public key on one line.
  GPG_B64="$(base64 -w0 < "$GPG_PUBLIC" 2>/dev/null || base64 < "$GPG_PUBLIC" | tr -d '\n')"
  GPG_KEY_LINE="GPGKey=${GPG_B64}"
  install -m 0644 "$GPG_PUBLIC" "$SITE_DIR/signing-key.asc"
  install -m 0644 "$GPG_PUBLIC" "$SITE_DIR/flatpak-signing-key.asc"
  echo "embedded GPGKey from $GPG_PUBLIC" >&2
fi

{
  cat <<REPO
[Flatpak Repo]
Title=${APP_TITLE} (GitHub Pages)
Url=${repo_url}
Homepage=https://github.com/${OWNER}/${REPO_NAME}
Comment=Personal Flatpak stream on GitHub Pages.
Description=Flatpak repository for ${APP_ID}.
DefaultBranch=${BRANCH}
REPO
  if [[ -n "$GPG_KEY_LINE" ]]; then
    echo "$GPG_KEY_LINE"
  fi
} > "$SITE_DIR/${REMOTE_NAME}.flatpakrepo"

{
  cat <<REF
[Flatpak Ref]
Title=${APP_TITLE}
Name=${APP_ID}
Branch=${BRANCH}
Url=${repo_url}
RuntimeRepo=https://dl.flathub.org/repo/flathub.flatpakrepo
SuggestRemoteName=${REMOTE_NAME}
IsRuntime=false
Homepage=https://github.com/${OWNER}/${REPO_NAME}
Comment=Installs ${APP_TITLE} and adds the GitHub Pages remote for updates.
REF
  if [[ -n "$GPG_KEY_LINE" ]]; then
    echo "$GPG_KEY_LINE"
  fi
} > "$SITE_DIR/${APP_ID}.flatpakref"

export PAGES_OWNER="$OWNER" PAGES_REPO="$REPO_NAME"
export FLATPAK_APP_ID="$APP_ID" FLATPAK_APP_TITLE="$APP_TITLE"
export FLATPAK_BRANCH="$BRANCH" FLATPAK_REMOTE_NAME="$REMOTE_NAME"
"${ROOT}/scripts/generate-flatpak-repo-index.sh" "$SITE_DIR"
echo "staged Pages site at $SITE_DIR"
