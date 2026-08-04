#!/usr/bin/env bash
# sign-flatpak-repo.sh
#
# Purpose: GPG-sign every OSTree tip in a Flatpak repo, then generate static
#   deltas. Order matters: deltas built before signatures make Flatpak clients
#   report "no signatures found" even when .commitmeta exists on HTTPS.
# Usage:   ./scripts/sign-flatpak-repo.sh [OSTREE_REPO]
# Needs:   ostree, flatpak, gpg; key via flatpak-gpg-import.sh env
# CI:      Yes. Call before stage-flatpak-pages.sh when shipping a signed remote.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPO_DIR="${1:-${ROOT}/repo}"

if [[ ! -f "$REPO_DIR/config" ]]; then
  echo "error: not an ostree repo: $REPO_DIR" >&2
  exit 1
fi
if ! command -v ostree >/dev/null 2>&1; then
  echo "error: ostree CLI required" >&2
  exit 1
fi
if ! command -v flatpak >/dev/null 2>&1; then
  echo "error: flatpak CLI required" >&2
  exit 1
fi

GPG_HOME="$("${ROOT}/scripts/flatpak-gpg-import.sh")"
GPG_KEY_ID="$(cat "${GPG_HOME}/.keyid")"
export GNUPGHOME="$GPG_HOME"
echo "signing $REPO_DIR with key $GPG_KEY_ID"

# Drop stale deltas so we never ship pre-sign delta superblocks.
rm -rf "$REPO_DIR/deltas" "$REPO_DIR/delta-indexes"

# Refresh appstream/summary without deltas first.
flatpak build-update-repo --prune \
  --gpg-sign="$GPG_KEY_ID" --gpg-homedir="$GPG_HOME" "$REPO_DIR"

sign_all_tips() {
  mapfile -t REFS < <(ostree --repo="$REPO_DIR" refs | sort -u)
  if [[ "${#REFS[@]}" -eq 0 ]]; then
    echo "error: no ostree refs in $REPO_DIR" >&2
    return 1
  fi
  for ref in "${REFS[@]}"; do
    commit="$(ostree --repo="$REPO_DIR" rev-parse "$ref")"
    echo "gpg-sign ref=$ref commit=$commit"
    ostree --repo="$REPO_DIR" gpg-sign --gpg-homedir="$GPG_HOME" "$commit" "$GPG_KEY_ID"
  done
  flatpak build-sign --gpg-sign="$GPG_KEY_ID" --gpg-homedir="$GPG_HOME" "$REPO_DIR" || true
}

sign_all_tips

# Generate static deltas from already-signed tips.
flatpak build-update-repo --generate-static-deltas --prune \
  --gpg-sign="$GPG_KEY_ID" --gpg-homedir="$GPG_HOME" "$REPO_DIR"

# update-repo may rewrite appstream tips; sign again, then resign summary only.
sign_all_tips
flatpak build-update-repo \
  --gpg-sign="$GPG_KEY_ID" --gpg-homedir="$GPG_HOME" "$REPO_DIR"

mapfile -t REFS < <(ostree --repo="$REPO_DIR" refs | sort -u)
missing=0
for ref in "${REFS[@]}"; do
  commit="$(ostree --repo="$REPO_DIR" rev-parse "$ref")"
  if ! ostree --repo="$REPO_DIR" show --print-detached-metadata-key=ostree.gpgsigs "$commit" >/dev/null 2>&1; then
    echo "error: missing GPG signature on ref $ref ($commit)" >&2
    missing=1
  fi
done
if [[ ! -s "$REPO_DIR/summary.sig" ]]; then
  echo "error: missing $REPO_DIR/summary.sig" >&2
  missing=1
fi
if [[ "$missing" -ne 0 ]]; then
  exit 1
fi

mkdir -p "${ROOT}/dist"
gpg --homedir "$GPG_HOME" --armor --export "$GPG_KEY_ID" > "${ROOT}/dist/flatpak-repo-public.asc"
# Convenience path used by stage-flatpak-pages.sh
cp -f "${ROOT}/dist/flatpak-repo-public.asc" "${ROOT}/packaging/flatpak-gpg/public.asc" 2>/dev/null || {
  mkdir -p "${ROOT}/packaging/flatpak-gpg"
  cp -f "${ROOT}/dist/flatpak-repo-public.asc" "${ROOT}/packaging/flatpak-gpg/public.asc"
}
echo "$GPG_KEY_ID" > "${ROOT}/packaging/flatpak-gpg/keyid.txt"

echo "GPG OK: signed ${#REFS[@]} ref tip(s) + summary.sig"
echo "public key: ${ROOT}/dist/flatpak-repo-public.asc"
