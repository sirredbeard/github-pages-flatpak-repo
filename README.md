# GitHub Pages as a Flatpak repository

A small template for publishing a Flatpak ostree repo over [GitHub Pages](https://docs.github.com/en/pages) so `flatpak install` / `flatpak update` can pull apps like any other HTTPS remote.

This is the Flatpak counterpart to [github-pages-rpm-repo](https://github.com/sirredbeard/github-pages-rpm-repo). Production shape matches [copilot-desktop-gtk](https://github.com/sirredbeard/copilot-desktop-gtk) (release builds the ostree tree, stages `.flatpakrepo` / `.flatpakref`, deploys Pages). Personal template. Not affiliated with GitHub or the Flatpak project.

## Why Pages

A Flatpak remote is mostly static files:

1. An ostree repository (`config`, `objects/`, `refs/`, `summary`, optional static deltas)
2. Optional human/client metadata (`.flatpakrepo`, `.flatpakref`)
3. A base URL clients can reach over HTTPS

GitHub Pages already serves static trees over HTTPS. You do not need a VPS or object storage for a personal or small-project app stream. Prefer [Flathub](https://flathub.org) when the app is ready for a wider audience.

## Layout

```
.
├── .github/workflows/publish-flatpak-repo.yml
├── scripts/stage-flatpak-pages.sh
├── scripts/generate-flatpak-repo-index.sh
├── repo/                         # ostree repo lands here in CI (or you commit one)
├── example/my-project.flatpakrepo
├── example/com.example.App.flatpakref
└── README.md
```

After deploy, the public base URL looks like:

`https://<user>.github.io/<repo>/repo/`

Client files live at the site root:

- `https://<user>.github.io/<repo>/<app-id>.flatpakref`
- `https://<user>.github.io/<repo>/<remote-name>.flatpakrepo`

## Client install

Recommended (adds the remote and installs the app so later `flatpak update` works):

```bash
flatpak install --user --from \
  https://USER.github.io/REPO/com.example.App.flatpakref
flatpak run com.example.App
```

Remote only:

```bash
flatpak remote-add --if-not-exists --user --no-gpg-verify \
  my-project \
  https://USER.github.io/REPO/my-project.flatpakrepo
flatpak install --user my-project com.example.App//stable
```

`--no-gpg-verify` is honest for an unsigned personal stream (same idea as `gpgcheck=0` on the RPM template). If other people should trust the packages, sign the ostree repo and put `GPGKey=` in the `.flatpakrepo` / `.flatpakref`.

## Workflow (what CI does)

1. Place or build a Flatpak ostree tree under `repo/` (`flatpak build-export` / `flatpak-builder --repo=`).
2. Run `flatpak build-update-repo --generate-static-deltas --prune repo` so clients are not stuck fetching thousands of tiny objects over Pages.
3. Stage `site/` with `scripts/stage-flatpak-pages.sh` (copies ostree to `site/repo`, writes `.flatpakrepo`, `.flatpakref`, indexes, `.nojekyll`).
4. Upload with `actions/upload-pages-artifact` and deploy with `actions/deploy-pages`.
5. Poll until the landing page (or `repo/config`) returns HTTP 200.

See [`.github/workflows/publish-flatpak-repo.yml`](.github/workflows/publish-flatpak-repo.yml).

For a real app release pipeline, build the ostree inside your builder image, cache `repo/` between runs, then deploy Pages from a host job (not from a custom container). That is how copilot-desktop-gtk wires `release.yml`.

## Generate HTML indexes

GitHub Pages does not turn a directory into a file listing. Without `index.html`, opening the repo URL in a browser is a 404 even when `flatpak` works. `scripts/generate-flatpak-repo-index.sh` writes a simple listing for `/` and `/repo/`.

```bash
export PAGES_OWNER=USER PAGES_REPO=REPO
export FLATPAK_APP_ID=com.example.App FLATPAK_APP_TITLE='Example App'
./scripts/stage-flatpak-pages.sh repo site
```

## Branch name

Export apps on branch `stable` (or set `DefaultBranch` / `Branch` in the client files and `FLATPAK_BRANCH` in CI). Keep the branch name consistent across `flatpak-builder --default-branch`, the manifest `branch:`, and the `.flatpakref`.

## Enable Pages on a new fork

1. Fork or use this template.
2. Repo **Settings → Pages → Build and deployment → Source: GitHub Actions**.
3. Allow the `github-pages` environment if the first deploy waits on approval.
4. Put a real ostree tree in `repo/` (or build one in the workflow), set `FLATPAK_APP_ID` / title in the workflow, and push to the default branch.
5. Watch `publish-flatpak-repo`, then open the Pages URL.

## Related

- RPM twin: [sirredbeard/github-pages-rpm-repo](https://github.com/sirredbeard/github-pages-rpm-repo)
- Production Flatpak Pages example: [sirredbeard/copilot-desktop-gtk](https://github.com/sirredbeard/copilot-desktop-gtk) at `https://sirredbeard.github.io/copilot-desktop-gtk/`
- Flatpak docs: [Hosting a repository](https://docs.flatpak.org/en/latest/hosting-a-repository.html), single-file bundles, `.flatpakref` / `.flatpakrepo`
