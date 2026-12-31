# Adding an app

An app is any repo with a Dockerfile that serves HTTP on a fixed port as a
non-root user and only writes to `/tmp` (the container runs with a read-only
root filesystem).

## 1. In the app repo

`.github/workflows/pipeline.yml`:

```yaml
name: pipeline
on:
  push:
    branches: [main]
  workflow_dispatch:   # run from any branch → deploys that branch to dev
permissions:
  contents: read
  packages: write
jobs:
  pipeline:
    uses: Kaptajn-Kasper/infrastructure/.github/workflows/app-pipeline.yml@main
    with:
      app: my-app
```

In the repo settings, make `main` require a pull request with a passing `ci` check.
Merging deploys to prod automatically, so this is the gate. The shared pipeline runs no
tests: the app needs its own `ci` workflow (see map-guesser-game).

Create the environments `preprod` and `prod` with deployment branches limited to `main`.
To approve each prod deploy by hand, add yourself as required reviewer on `prod`.

In org settings, add the repo to the `vm-deploy` runner group's repository list.

Use runtime configuration (env vars from `/etc/apps/<app>/<env>.env`) rather
than build-time config, so the same image can run in every environment.

## 2. In this repo

Copy `apps/map-guesser-game/` to `apps/my-app/` and adjust:

- `app.conf`: `IMAGE` (`ghcr.io/kaptajn-kasper/<repo-name>`), `HOST`, `PORT`, `ENVS`
- `compose.yml`: the env file path, the health check URL/port, the network alias,
  and limits

If the app needs to know its own address, pass on `ORIGIN` as `apps/home-keeper/` does.
`bin/deploy` sets it from `app.conf`, e.g. `https://my-app-dev.kaptajnkasper.net`.

If the app stores data, prefer SQLite in a named volume, like `apps/home-keeper/`, and
list it under "App data" in the README. If it needs a database server, add that as a second
service on an internal network, with a named volume. Only the web service joins `edge`.

Merge. The server applies the change by itself within about 5 minutes of CI passing.

## 3. On the server

Fill in `/etc/apps/my-app/{dev,preprod,prod}.env`. `infra-apply` creates them
empty.

## 4. First deploy

Merge to `main` in the app repo. Dev, preprod and prod deploy one after the other, each
once the previous one is healthy. To try it on dev first, run the pipeline by hand from
another branch.

The wildcard DNS record already covers `<host>.kaptajnkasper.net` and
`<host>-<env>.kaptajnkasper.net`.

## Error pages

Caddy shows a branded page (`caddy/errors/error.html`) when an app is down, and
replaces the app's own 403, 404, 405, 410, 429 and 5xx responses with it. This only
applies to browser page loads (`Accept: text/html`); API calls get the app's response
unchanged, and so do 400, 401 and 422.
