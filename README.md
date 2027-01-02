# Infrastructure

One Hetzner VM that hosts small hobby web apps. Each app has `dev`, `preprod`
and `prod` environments, deployed from GitHub Actions through a self-hosted
runner on the VM.

```
push to main ─► build image (GitHub-hosted) ─► ghcr.io/kaptajn-kasper/<app>@sha256:…
             ─► deploy dev      (self-hosted runner → sudo deploy)
             ─► deploy preprod  (automatic, once dev is healthy)
             ─► deploy prod     (automatic, once preprod is healthy)
```

**Merging to an app's `main` releases it to prod.** The checks on the pull request are
the gate, so `main` must require them (see [One-time GitHub settings](#one-time-github-settings)).

See [docs/SECURITY.md](docs/SECURITY.md) for the security model, and
[docs/REDESIGN-PLAN.md](docs/REDESIGN-PLAN.md) for the original design rationale.
The website `kaptajnkasper.net` is not on this server: see [docs/WEBSITE.md](docs/WEBSITE.md).

## Layout

| Path | Purpose |
|------|---------|
| `bootstrap.sh` | Complete host provisioning (users, SSH, Docker, swap), then `infra-apply`. Idempotent. |
| `cloud-init.yaml` | Optional wrapper that runs `bootstrap.sh` on a brand-new server |
| `bin/deploy` | The only command CI may run as root: deploy a digest-pinned image to one app env |
| `bin/infra-apply` | Sync this repo onto the host: scripts, sudoers, automatic updates, Caddy, site config |
| `bin/infra-auto-apply`, `systemd/` | Timers on the host that run `infra-apply`: for new commits on `main`, and every night |
| `bin/install-runner` | Register the GitHub Actions runner as the unprivileged `runner` user |
| `bin/render-caddy-sites` | Generate Caddy site blocks from `apps/*/app.conf` |
| `bin/check-live` | Run by GitHub every day: does the server apply this repo, and do the apps answer? |
| `caddy/` | Edge proxy (automatic HTTPS) on the `edge` Docker network |
| `test/server.sh` | Run by `ci`: applies the change to a throwaway server with all apps running |
| `apps/<app>/` | `app.conf` (image, hostname, port, envs) and hardened `compose.yml` |
| `.github/workflows/app-pipeline.yml` | Reusable workflow that app repos call |

On the host:

| Path | Purpose |
|------|---------|
| `/srv/infra` | Checkout of this repo |
| `/etc/apps/<app>/<env>.env` | Runtime config and secrets per app env (root, 0600) |
| `/etc/infra/caddy/` | Generated site blocks and non-prod basic auth |
| `/var/lib/deploy/<app>-<env>.image` | Image currently deployed per env |
| `/var/log/deploy.log` | Deploy history (use it to find digests for rollback) |

## Setting up the server

This works on a **rebuilt** server (Hetzner Console → server → Rebuild →
Ubuntu 24.04), which keeps the server's price and IP address. A rebuild wipes
the disk, so first copy anything you still need off the old system: the env files in
`/etc/apps/`, and the data of apps with a database (see [App data](#app-data)).

**1. Hetzner Cloud Firewall** (Console → Firewalls), inbound rules:

| Protocol | Port | Source |
|----------|------|--------|
| TCP | 22 | your IP (`/32`) |
| TCP | 80 | any |
| TCP | 443 | any |
| UDP | 443 | any |

**2. Rebuild the server** with the plain **Ubuntu 24.04** image, and attach the
firewall. Avoid the "Docker CE" app image; `bootstrap.sh` installs Docker itself.

**3. DNS:** create an A record `*.kaptajnkasper.net` (and the bare
`kaptajnkasper.net` if used) pointing to the server IP.

**4. Bootstrap:** log in as root (with the SSH key or root password Hetzner
gives you after the rebuild) and run:

```bash
ssh root@<server-ip>
git clone https://github.com/Kaptajn-Kasper/infrastructure.git /srv/infra

# Runner token: github.com/organizations/Kaptajn-Kasper/settings/actions/runners/new
/srv/infra/bootstrap.sh \
  --ssh-key "ssh-ed25519 AAAA… you@laptop" \
  --runner-token <runner-registration-token>
```

- `--ssh-key` is the public key you log in with from now on. If you leave it
  out, root's `authorized_keys` is copied, which works when Hetzner installed
  your key during the rebuild.
- `--runner-token` can be left out and the runner registered later with
  `sudo /srv/infra/bin/install-runner <token>`.
- To see the password for dev and preprod (user `preview`), run
  `sudo head -n1 /etc/infra/caddy/auth.caddy`.
- Root login over SSH is disabled at the end. **Keep the root session open**
  and check `ssh admin@<server-ip>` in a new terminal before closing it.

The script is idempotent, so you can re-run it if something fails half-way.

For a brand-new server, `cloud-init.yaml` runs the same steps automatically when
pasted into "Cloud config" (with your SSH key selected at creation).

**5. App config:** fill in `/etc/apps/<app>/<env>.env` for each app (e.g.
`MAPTILER_KEY=…`).

**6. Deploy the apps:** in each app repo, go to Actions → `pipeline` → Run workflow, on
`main`. It builds the app and deploys it to dev, preprod and prod, like a merge does.

**7. Let people in again:** home-keeper starts without accounts on a new server. Make an
invitation to start the first home, and open the link it prints:

```bash
docker exec home-keeper-prod-web-1 node server/dist/invite.js
```

## Day-to-day

Changes merged to this repo (new app, Caddy tweak, script change) are applied
automatically: the server checks `main` every 5 minutes and applies a new commit
once its `ci` run has passed. A commit whose CI failed is not applied. Changes to
`bootstrap.sh` only take effect when you re-run it.

`ci` tries the change first: `test/server.sh` sets up a server with the live version and all
apps, applies the change, and checks that every app keeps running. `bootstrap.sh` is not run.

Dependabot opens a pull request each month if there is a new Caddy version. Merging it
updates Caddy on the server, which interrupts all sites for a few seconds.

Every night at 04:30 UTC the applied version is applied again. That undoes manual
changes to what `infra-apply` manages: its scripts, the runner's sudo rule, the settings
for automatic updates, Caddy and the generated site blocks. Env files and app containers are left alone.
If files in `/srv/infra` itself were edited, nothing is applied until the edit is undone.

`live-check` runs on GitHub every morning. It checks that all apps answer, and that
<https://status.kaptajnkasper.net> shows the latest version, applied within a day. GitHub
emails you when it fails. GitHub turns it off after 60 days without commits here; turn it on
again under Actions → `live-check`.

```bash
# What was applied last, and what happened recently
cat /var/lib/infra/applied
journalctl -u infra-auto-apply -u infra-nightly-apply --since today

# Apply now, without waiting for CI
sudo infra-apply

# Pause automatic applies (the next infra-apply turns them on again)
sudo systemctl disable --now infra-auto-apply.timer infra-nightly-apply.timer

# Roll back prod to an earlier image
grep map-guesser-game-prod /var/log/deploy.log
sudo deploy map-guesser-game prod ghcr.io/kaptajn-kasper/map-guesser-game@sha256:<digest>

# Logs and status
docker compose ls
docker logs -f map-guesser-game-prod-web-1
journalctl -u 'actions.runner.*' -f
```

If an image is not cached locally, the manual `deploy` needs registry access first:
`sudo docker login ghcr.io` with a token that has `read:packages`. Without `sudo` it has no
effect, as `sudo deploy` uses root's login.

## App data

Most apps store nothing on the server. These do, in a Docker volume per environment:

| App | Volume | Contents |
|-----|--------|----------|
| home-keeper | `home-keeper-<env>_data` | SQLite database with all homes and accounts |
| rescue-boat | `rescue-boat-<env>_data` | SQLite database with battles between players, deleted after 30 days. Not worth copying |

Deploys and restarts keep the volumes. **There are no backups: rebuilding the server, or
`docker compose down -v` and `docker volume prune -a`, deletes the data for good.** To take
a copy before a rebuild:

```bash
docker stop home-keeper-prod-web-1
docker run --rm -v home-keeper-prod_data:/data:ro -v "$PWD":/out alpine tar czf /out/home-keeper-prod.tgz -C /data .
docker start home-keeper-prod-web-1
```

## Adding an app

See [docs/ADDING-AN-APP.md](docs/ADDING-AN-APP.md).

## One-time GitHub settings

The repos are public, so the self-hosted runner must only ever run jobs defined
in this repo. Set these up before registering the runner:

1. **Runner group:** Org settings → Actions → Runner groups → New group `vm-deploy`.
   - Repository access: *Selected repositories* (the app repos). Tick "Allow public repositories".
   - Workflow access: *Selected workflows*:
     `Kaptajn-Kasper/infrastructure/.github/workflows/app-pipeline.yml@refs/heads/main`
2. **Fork PRs:** Org settings → Actions → General → "Require approval for all
   external contributors" (or stricter).
3. **Branch protection** on `main` of this repo. It defines what the runner may do.
4. **Per app repo:**
   - Settings → Rules: `main` requires a pull request and a passing `ci` check. This is
     the only gate before prod.
   - Settings → Environments: limit the deployment branches of `preprod` and `prod` to `main`.
   - Optional: add yourself as required reviewer on `prod`. The pipeline then waits for
     your approval before each prod deploy.
