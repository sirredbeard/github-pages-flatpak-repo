# GitHub Pages as a Flatpak repository for Flatpak apps

A small template for publishing a Flatpak ostree repo over
[GitHub Pages](https://docs.github.com/en/pages) so `flatpak install` and
`flatpak update` can pull apps like any other HTTPS remote.

Personal template. Not affiliated with GitHub or the Flatpak project.
Prefer [Flathub](https://flathub.org) when an app is ready for a wider
audience.

## Why GitHub Pages

A Flatpak remote is mostly static files:

1. An ostree repository (`config`, `objects/`, `refs/`, `summary`, optional
   static deltas)
2. Optional client metadata (`.flatpakrepo`, `.flatpakref`)
3. A base URL clients can reach over HTTPS

GitHub Pages already serves static trees over HTTPS. You do not need a VPS
or object storage for a personal or small-project app stream.

## One-time setup (required)

The Actions `GITHUB_TOKEN` can **deploy** to Pages. It often **cannot
create** the Pages site the first time (`Resource not accessible by
integration`). Do this once per repo before the workflow will succeed:

1. Repo **Settings → Pages → Build and deployment → Source: GitHub Actions**
2. Or from a machine with admin auth:

```bash
gh api -X POST "repos/OWNER/REPO/pages" \
  -f build_type=workflow \
  -f source[branch]=main \
  -f source[path]=/
```

3. If the first deploy waits on approval, allow the `github-pages`
   environment for your default branch
   (**Settings → Environments → github-pages**).

## Layout

```
.
├── .github/workflows/publish-flatpak-repo.yml
├── scripts/stage-flatpak-pages.sh
├── scripts/generate-flatpak-repo-index.sh
├── repo/                              # drop ostree tree here (or build in CI)
├── example/my-project.flatpakrepo     # sample client remote file
├── example/com.example.App.flatpakref # sample client app ref
└── README.md
```

After deploy, the public ostree base URL looks like:

`https://<user>.github.io/<repo>/repo/`

Client files at the site root:

- `https://<user>.github.io/<repo>/<remote-name>.flatpakrepo`
- `https://<user>.github.io/<repo>/<app-id>.flatpakref`

## Client install (updates)

Recommended (adds the remote and installs the app so later
`flatpak update` works):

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

`--no-gpg-verify` is honest for an unsigned personal stream (same idea as
`gpgcheck=0` on a DNF Pages repo). If other people should trust the
packages, sign the ostree repo and put `GPGKey=` in the `.flatpakrepo` /
`.flatpakref`.

Copy the samples under [example/](example/) and replace `USER` / `REPO` /
app id.

After install, `flatpak info` should show your remote name as **Origin**,
not `sideload`.

## `.flatpakref` vs single-file `.flatpak`

* **`.flatpakref` or `remote-add` + install** - updates via `flatpak update`.
  Origin is your remote name.
* **`.flatpak` bundle with `build-bundle --repo-url=`** - install can register
  that URL for updates when the client honors the metadata.
* **`.flatpak` bundle without `--repo-url`** - Origin stays `sideload`. No
  automatic updates.

GNOME Software is not wrong when it shows **No Software Repository
Included** on a plain sideload bundle: that file did not carry a repo URL,
so Software will not update it. That banner is about the **install path**,
not about whether you also host an ostree on Pages.

For an updatable product:

1. Host the ostree on Pages (this template).
2. Tell users to install from the `.flatpakref` (or your `.flatpakrepo`).
3. If you still ship a `.flatpak` on GitHub Releases, build it with
   `flatpak build-bundle --repo-url=https://USER.github.io/REPO/repo/` so
   install can register the same remote. Keep documenting the `.flatpakref`
   as the default.

## What CI does

1. Take an ostree tree from `repo/` (add your own `flatpak-builder --repo=`
   step above that for a real app).
2. Run `flatpak build-update-repo --generate-static-deltas --prune` when a
   real repo is present (static deltas matter on Pages; many tiny objects
   are painful over HTTPS).
3. Stage `site/` with `scripts/stage-flatpak-pages.sh` (copies ostree to
   `site/repo`, writes `.flatpakrepo`, `.flatpakref`, indexes, `.nojekyll`).
4. Assert `.nojekyll` and staging markers before upload.
5. Upload with `actions/upload-pages-artifact` and deploy with
   `actions/deploy-pages`.
6. Poll until the landing page (or `repo/config`) returns HTTP 200.

See [`.github/workflows/publish-flatpak-repo.yml`](.github/workflows/publish-flatpak-repo.yml).

For a full app release pipeline, build the ostree inside your builder
image, cache `repo/` between runs, deploy Pages from a **host** job (not
from a custom container), then verify with a fresh install from the live
`.flatpakref` / remote (assert Origin and remote URL). Do not treat a
green bundle-only smoke as proof of updates.

## HTML indexes

```bash
export PAGES_OWNER=USER PAGES_REPO=REPO
export FLATPAK_APP_ID=com.example.App FLATPAK_APP_TITLE='Example App'
./scripts/stage-flatpak-pages.sh repo site
```

`scripts/generate-flatpak-repo-index.sh` writes listings for `/` and
`/repo/`. Pages has no autoindex; a bare directory URL is a browser 404
even when `flatpak` works.

## Branch name

Export apps on branch `stable` (or set `DefaultBranch` / `Branch` in the
client files and `FLATPAK_BRANCH` in CI). Keep the name consistent across
`flatpak-builder --default-branch`, the manifest `branch:`, and the
`.flatpakref`.

## Verify with flatpak

Staged tree before deploy:

```bash
flatpak remote-add --if-not-exists --user --no-gpg-verify \
  myrepo file:///path/to/site/repo
flatpak install --user myrepo com.example.App//stable
flatpak info --user com.example.App
```

Live Pages URL after deploy:

```bash
curl -fsSL https://USER.github.io/REPO/repo/config | head
flatpak install --user --from \
  https://USER.github.io/REPO/com.example.App.flatpakref
flatpak info --user -o com.example.App   # should be your remote name
flatpak remote-ls --user my-project
flatpak update --user
```

## Lessons that matter

* **Enable Pages before the first deploy.** `configure-pages` with
  `enablement: true` still fails when the token cannot create the site.
  Set Source to GitHub Actions once (UI or `gh api`), then deploy.
* **`.nojekyll` is required** if any path looks like something Jekyll
  would skip or rewrite.
* **Ship `index.html` for humans.** `flatpak` does not need it; people
  clicking the Pages URL do.
* **Poll `repo/config` (or the landing page) after deploy.** The deploy
  action can succeed before the CDN edge serves the new tree.
* **Do not cancel in-flight Pages deploys.** Queue the next run instead of
  tearing down a half-published repo.
* **Generate static deltas.** Pages is fine for ostree; thousands of tiny
  object GETs without deltas are not.
* **Deploy Pages from the host runner.** `actions/deploy-pages` is unhappy
  inside arbitrary build containers; build the ostree elsewhere, stage on
  the Ubuntu job, then deploy.
* **Empty `repo/` is a valid smoke test.** You still get landing pages and
  `.flatpakrepo` / `.flatpakref` URLs before the first real export.
* **Document `.flatpakref` as the updatable install.** GNOME Software's
  **No Software Repository Included** on a plain `.flatpak` sideload is
  expected. Fix the install path (or embed `--repo-url` on the bundle),
  not the ostree host alone.
* **Assert Origin in CI.** After install from the live remote, require
  `Origin: <your-remote>` and a remote URL under `*.github.io/*/repo/`.
  Bundle-only install can still leave `sideload` if `--repo-url` was
  omitted.

## Related

* Twin template for RPMs:
  [github-pages-rpm-repo](https://github.com/sirredbeard/github-pages-rpm-repo)
* [GitHub Pages](https://docs.github.com/en/pages) and
  [deploying Pages with Actions](https://docs.github.com/en/pages/getting-started-with-github-pages/configuring-a-publishing-source-for-your-github-pages-site#publishing-with-a-custom-github-actions-workflow)
* Flatpak docs: [Hosting a repository](https://docs.flatpak.org/en/latest/hosting-a-repository.html),
  `.flatpakref` / `.flatpakrepo`, `flatpak build-bundle --repo-url`
