#!/usr/bin/env bash
# generate-flatpak-repo-index.sh
#
# Purpose: Write simple HTML listings for a Pages-hosted Flatpak ostree repo.
#   GitHub Pages has no autoindex; without index.html a browser 404s on dirs.
# Usage:   ./scripts/generate-flatpak-repo-index.sh SITE_DIR
# Needs:   bash, find; SITE_DIR/repo/ must exist (ostree optional).
# Env:     PAGES_OWNER, PAGES_REPO, FLATPAK_APP_ID, FLATPAK_APP_TITLE,
#          FLATPAK_BRANCH, FLATPAK_REMOTE_NAME
# CI:      Yes. Called from stage-flatpak-pages.sh / publish-flatpak-repo.yml.
set -euo pipefail

SITE_DIR="${1:?usage: $0 SITE_DIR}"
REPO_DIR="$SITE_DIR/repo"
test -d "$REPO_DIR"

OWNER="${PAGES_OWNER:-USER}"
REPO_NAME="${PAGES_REPO:-REPO}"
APP_ID="${FLATPAK_APP_ID:-com.example.App}"
APP_TITLE="${FLATPAK_APP_TITLE:-Example App}"
BRANCH="${FLATPAK_BRANCH:-stable}"
REMOTE_NAME="${FLATPAK_REMOTE_NAME:-$REPO_NAME}"
pages_root="https://${OWNER}.github.io/${REPO_NAME}/"
repo_url="${pages_root}repo/"
generated_at="$(date -u +'%Y-%m-%d %H:%M UTC')"

: > "$SITE_DIR/.nojekyll"
[[ -f "$REPO_DIR/manifest.txt" ]] || : > "$REPO_DIR/manifest.txt"

{
  cat <<HTML
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${REPO_NAME} Flatpak repo</title>
<style>
  body { font-family: system-ui, sans-serif; line-height: 1.45; max-width: 52rem;
         margin: 1.5rem auto; padding: 0 1rem; }
  code { font-family: ui-monospace, monospace; font-size: 0.92em; }
  pre { background: #1112; padding: 0.75rem 1rem; overflow-x: auto; }
  table { border-collapse: collapse; width: 100%; margin: 0.75rem 0 1.25rem; }
  th, td { text-align: left; padding: 0.35rem 0.5rem; border-bottom: 1px solid #8884; }
  .muted { opacity: 0.8; font-size: 0.92rem; }
</style>
</head>
<body>
<h1>Flatpak repository</h1>
<p class="muted">Generated ${generated_at}. Base URL: <code>${repo_url}</code></p>
<p>
This tree is a normal Flatpak ostree repository hosted on GitHub Pages.
Browsers do not get automatic directory listings here, so this page is the human index.
Point a <code>.flatpakrepo</code> / <code>.flatpakref</code> at the site root, or add the remote by URL.
</p>
<h2>Install ${APP_TITLE}</h2>
<pre>flatpak install --user --from ${pages_root}${APP_ID}.flatpakref
flatpak run ${APP_ID}</pre>
<p class="muted">
Unsigned personal stream: Flatpak may ask you to confirm a remote without GPG.
Prefer signing and a <code>GPGKey=</code> line when others should trust the stream.
</p>
<h2>Quick links</h2>
<ul>
  <li><a href="../${APP_ID}.flatpakref"><code>${APP_ID}.flatpakref</code></a></li>
  <li><a href="../${REMOTE_NAME}.flatpakrepo"><code>${REMOTE_NAME}.flatpakrepo</code></a></li>
  <li><a href="manifest.txt"><code>manifest.txt</code></a></li>
  <li><a href="config"><code>config</code></a> (ostree, when present)</li>
  <li><a href="../">Site root</a></li>
</ul>
<h2>Refs</h2>
<table>
<thead><tr><th>Path</th></tr></thead>
<tbody>
HTML
  if [[ -d "$REPO_DIR/refs" ]]; then
    while IFS= read -r -d '' f; do
      rel="${f#"$REPO_DIR"/}"
      printf '<tr><td><code>%s</code></td></tr>\n' "$rel"
    done < <(find "$REPO_DIR/refs" -type f -print0 2>/dev/null | sort -z)
  else
    printf '<tr><td class="muted">No refs yet (empty smoke publish).</td></tr>\n'
  fi
  cat <<'HTML'
</tbody>
</table>
</body>
</html>
HTML
} > "$REPO_DIR/index.html"

cat > "$SITE_DIR/index.html" <<HTML
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${REPO_NAME}</title>
</head>
<body style="font-family:system-ui,sans-serif;max-width:40rem;margin:2rem auto;padding:0 1rem;line-height:1.45">
<h1>${REPO_NAME}</h1>
<p>Static Flatpak ostree repository on GitHub Pages.</p>
<ul>
  <li><a href="${APP_ID}.flatpakref"><code>${APP_ID}.flatpakref</code></a></li>
  <li><a href="${REMOTE_NAME}.flatpakrepo"><code>${REMOTE_NAME}.flatpakrepo</code></a></li>
  <li><a href="repo/">Ostree repository (<code>repo/</code>)</a></li>
</ul>
<pre>flatpak remote-add --if-not-exists --user --no-gpg-verify \\
  ${REMOTE_NAME} ${pages_root}${REMOTE_NAME}.flatpakrepo
flatpak install --user ${REMOTE_NAME} ${APP_ID}//${BRANCH}</pre>
</body>
</html>
HTML

echo "Wrote indexes under $SITE_DIR"
