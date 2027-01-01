# Security model

## Boundaries

| Layer | Control |
|-------|---------|
| Network | Hetzner Cloud Firewall (outside the VM): 80/443 from anywhere, 22 from your IP only. Containers publish no ports, except Caddy on 80/443. |
| SSH | Key-only, `PermitRootLogin no`, `AllowUsers admin`. |
| Admin | `admin` has `NOPASSWD` sudo (accepted trade-off: the SSH key plus the IP allowlist is the boundary). |
| CI runner | In the `vm-deploy` runner group, which only admits jobs from this repo's `app-pipeline.yml` on `main`. App repos and fork PRs cannot run their own jobs on it. Runs as `runner`: not in the docker group, no SSH keys. Its only sudo right is `/usr/local/bin/deploy`. |
| Prod gate | Each app repo's `main` requires a pull request with a passing `ci` check. After that, prod deploys automatically. Required reviewers on the app's `prod` environment add a manual approval, if you want one. |
| `deploy` | Accepts only a known app, a listed env, and that app's own GHCR image pinned by digest. It runs only compose files from this repo. Registry tokens are used once, from a temporary Docker config. |
| Actions | Third-party actions in workflows are pinned by commit, so a moved version tag cannot change what runs. |
| Containers | Read-only rootfs, `cap_drop: ALL`, `no-new-privileges`, memory and pid limits, no host mounts, only the `edge` network. An app with a database has one named volume. |
| Non-prod | Basic auth and `X-Robots-Tag: noindex` on every non-prod hostname. |
| Patching | `unattended-upgrades` for Ubuntu and Docker, with automatic reboot at 04:00 UTC. Containers restart automatically. |
| Secrets | Live only in `/etc/apps/**` and `/etc/infra/caddy/auth.caddy` (root, 0600), and your password manager. Never in git or in images. |

## What a compromised workflow can do

Anyone who can push to an app repo's `main` (only you) can get an image they
built deployed to dev, preprod and prod, with no manual step. That means they can replace that app's
containers with arbitrary code. That code runs inside the sandbox above,
without host access, root capabilities or other apps' secrets.

Changing *how* containers run (mounts, capabilities, networks) requires a change
to this repo. The server applies `main` by itself, as root, once `ci.yml` has passed
(`bin/infra-auto-apply`). **Whoever can merge to this repo's `main` therefore
controls the server**, so `main` requires a pull request, and merges here should
stay a decision by a person. The server only pulls: the CI runner cannot start an
apply or choose what is applied. `status.kaptajnkasper.net` shows anyone which commit was
applied and when, which reveals nothing that isn't already in this public repo.

## Recovery

There are no backups by design. Everything is rebuilt from git, GHCR images, and
the env files kept in your password manager. The exception is app data in Docker volumes
(the databases of home-keeper and rescue-boat), which a rebuild deletes for good: see "App data" in the README. The server holds no GitHub
credentials: the infra repo is public and cloned over HTTPS, and registry tokens
are per-job. If in doubt, rebuild the server
(see README).
