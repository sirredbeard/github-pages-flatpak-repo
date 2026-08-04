# Flatpak repository GPG signing

Sign the GitHub Pages OSTree remote so unprivileged `flatpak update` and
GNOME Software can pull **system** installs. Without signatures, Flatpak
refuses non-root system updates with:

`Can't pull from untrusted non-gpg verified remote`

Polkit can authorize Deploy for wheel. It cannot replace Flatpak's trust
check for unsigned HTTPS system remotes.

## What must be signed

`flatpak build-sign` alone only signs `app/*` commits. Clients also pull:

- `appstream2/x86_64` (GNOME Software catalog)
- `appstream/x86_64`
- `screenshots/x86_64`

Those tips need `ostree.gpgsigs` in `.commitmeta`.

## Order (hard requirement)

Static delta pulls do **not** apply detached `.commitmeta`. If you build
deltas before tips are signed, Flatpak fails with:

`GPG verification enabled, but no signatures found`

even when HTTPS serves `.commitmeta` and
`ostree pull --disable-static-deltas` verifies a good signature.

Correct order (see `scripts/sign-flatpak-repo.sh`):

1. Refresh appstream **without** static deltas
2. `ostree gpg-sign` every ref tip
3. `flatpak build-update-repo --generate-static-deltas --gpg-sign`
4. Re-sign tips if update-repo rewrote appstream; resign summary
5. Prove a **default** (delta) pull of app + appstream2 with
   `scripts/verify-flatpak-repo-gpg.sh`

## Files

| Path | Role |
| --- | --- |
| `public.asc` | Public key (commit when you publish a signed stream) |
| `keyid.txt` | Short key id (commit with the public key) |
| Private key | **Not** in git |

`packaging/flatpak-gpg/` is accepted as a fallback path for older copies
of this template. Prefer `packaging/gpg/`.

## Actions secrets

| Secret | Required | Contents |
| --- | --- | --- |
| `GPG_PRIVATE_KEY` | To sign in CI | Full armored private key |
| `GPG_PUBLIC_KEY` | Optional | Armored public key |
| `GPG_KEY_ID` | Optional | Short key id if several keys exist |

```bash
./scripts/flatpak-gpg-import.sh --generate

gh secret set GPG_PRIVATE_KEY -R OWNER/REPO < private.asc
gh secret set GPG_PUBLIC_KEY -R OWNER/REPO < packaging/gpg/public.asc
gh secret set GPG_KEY_ID -R OWNER/REPO -b "$(tr -d ' \n' < packaging/gpg/keyid.txt)"
gh secret list -R OWNER/REPO
```

GitHub never returns secret values after set. Keep an offline private
copy outside the repo.

## Local

```bash
export GPG_PRIVATE_KEY_FILE=/path/to/private.asc
# or: export GPG_HOME=/path/to/gnupg
./scripts/sign-flatpak-repo.sh repo
./scripts/verify-flatpak-repo-gpg.sh repo dist/flatpak-repo-public.asc   com.example.App stable
./scripts/stage-flatpak-pages.sh repo site
```

## Rotate

1. Generate a new key; commit `public.asc` / `keyid.txt`
2. Replace Actions secrets
3. Re-sign the ostree (sign tips, then deltas); deploy Pages
4. Clients with an old remote key need
   `flatpak remote-modify --gpg-import=...` or a fresh install from the
   updated `.flatpakref` (`GPGKey=`).

Resign Pages before you expect clients to verify the new key.


This directory is a fallback. Prefer `packaging/gpg/`.
