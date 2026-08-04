# Flatpak repo GPG signing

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

- `public.asc` - public key (commit when you publish a signed stream)
- `keyid.txt` - key id (commit with the public key)
- Private key is **not** in git. CI uses secret `FLATPAK_GPG_PRIVATE_KEY`
  (armored private key body). Local builds use `FLATPAK_GPG_HOME` or
  `FLATPAK_GPG_PRIVATE_KEY_FILE`.

## Rotate

1. `./scripts/flatpak-gpg-import.sh --generate`
2. Commit `public.asc` / `keyid.txt`
3. Update the Actions secret
4. Re-export and sign the repo; deploy Pages
