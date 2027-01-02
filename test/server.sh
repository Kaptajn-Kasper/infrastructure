#!/usr/bin/env bash
# test/server.sh — try a change on a real server before the real server gets it.
#
# Usage (only on a throwaway Ubuntu machine, as it takes over the host):
#   sudo CI=true test/server.sh <version now live> <changed version>
#
# 1. sets up a server with the live version, with every app running in dev and prod
# 2. applies the change like infra-auto-apply does; every app must keep running
# 3. deploys every app again with the changed version
# 4. deploys a broken app, which must leave the old one running
# 5. applies once more from scratch, as on a rebuilt server
#
# The apps are built from their own main branch, as their images are private.
set -euo pipefail

INFRA_DIR=/srv/infra
AUTH_FILE=/etc/infra/caddy/auth.caddy
DOMAIN=kaptajnkasper.net

step() { echo; echo "=== $*"; }
die() { echo "::error::server test: $*" >&2; exit 1; }

[[ ${CI:-} == true && $EUID -eq 0 ]] || die "only for CI, as root: it takes over the machine"
live=${1:?usage: server.sh <version now live> <changed version>}
changed=${2:?usage: server.sh <version now live> <changed version>}
source_dir=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
# The checkout belongs to another user than root
git config --global --add safe.directory '*'

show_logs() {
  [[ $? -eq 0 ]] && return
  ss -tanp '( sport = :80 or sport = :443 )'
  docker ps -a
  docker logs --tail 50 caddy-caddy-1
}
trap show_logs EXIT

# Apps that are live and stay. A new app may not have a main branch to build yet.
apps=()
for conf_file in "$source_dir"/apps/*/app.conf; do
  app=$(basename "$(dirname "$conf_file")")
  if git -C "$source_dir" cat-file -e "$live:apps/$app/app.conf" 2>/dev/null; then apps+=("$app"); fi
done
host_of() { sed -n 's/^HOST=//p' "$INFRA_DIR/apps/$1/app.conf"; }

# As a visitor, but without DNS or real certificates
visit() {
  local host=$1 path=$2
  shift 2
  curl -ksS --max-time 10 --retry 5 --retry-delay 1 --retry-connrefused \
    --resolve "$host.$DOMAIN:443:127.0.0.1" "$@" "https://$host.$DOMAIN$path"
}
status_of() { visit "$@" -o /dev/null -w '%{http_code}'; }

# Reads the whole page before searching it: curl fails if its reader stops early
shows() {
  local page
  page=$(visit "$1" "$2" -f) && grep -q "$3" <<<"$page"
}

check_sites() {
  local app host
  for app in "${apps[@]}"; do
    host=$(host_of "$app")
    shows "$host" / '<app-root>' || die "$app does not answer in prod"
    [[ $(status_of "$host-dev" /) == 401 ]] || die "$app in dev does not ask for a password"
    [[ $(status_of "$host-dev" / -u preview:ci) == 200 ]] || die "$app does not answer in dev"
  done
  for app in home-keeper rescue-boat; do
    shows "$app" /api/health '"ok"' || die "$app's database does not answer"
  done
  echo "all apps answer"
}

use_version() { git -C "$INFRA_DIR" checkout -q --detach "$1"; }
apply() { "$INFRA_DIR/bin/infra-apply" --no-pull; }
# The daily check, sent to this machine instead of the real server
check_live() {
  CURL_OPTIONS="-k --retry 0 --connect-to ::127.0.0.1:443" "$INFRA_DIR/bin/check-live" "$INFRA_DIR"
}
expect_problem() {
  local output
  if output=$(check_live 2>&1); then die "the daily check missed: $1"; fi
  grep -q "$1" <<<"$output" || die "the daily check says something else than '$1': $output"
}
running() { docker ps -q --filter label=com.docker.compose.service=web | sort; }

deploy_app() {
  local env
  for env in dev prod; do
    deploy "$1" "$env" "$(<"$work/$1.ci")" </dev/null
  done
}
deploy_all() {
  local app pids=()
  for app in "${apps[@]}"; do deploy_app "$app" & pids+=($!); done
  for pid in "${pids[@]}"; do wait "$pid" || die "an app was not deployed"; done
}

# build <app> <tag> <docker build arguments…>; its full name goes in $work/<app>.<tag>
build() {
  local app=$1 tag=$2 repo=ghcr.io/kaptajn-kasper/$1
  shift 2
  docker build -q -t "$repo:$tag" "$@" >/dev/null
  docker image inspect -f '{{index .RepoDigests 0}}' "$repo:$tag" >"$work/$app.$tag"
}

step "Building the apps"
# This way of storing images gives them a digest without a registry. Ports are opened only on
# 127.0.0.1, which visit() uses: GitHub's machine can have a program of its own on port 443 of
# another local address, and then Caddy can't have the port on all of them.
install -d /etc/docker
[[ -s /etc/docker/daemon.json ]] || echo '{}' >/etc/docker/daemon.json
jq '.features["containerd-snapshotter"] = true
  | ."default-network-opts".bridge["com.docker.network.bridge.host_binding_ipv4"] = "127.0.0.1"' \
  /etc/docker/daemon.json >"$work/daemon.json"
cp "$work/daemon.json" /etc/docker/daemon.json
systemctl restart docker
pids=()
for app in "${apps[@]}"; do
  build "$app" ci "https://github.com/Kaptajn-Kasper/$app.git#main" & pids+=($!)
done
for pid in "${pids[@]}"; do wait "$pid" || die "an app could not be built"; done

step "Setting up a server with the live version, ${live:0:7}"
git clone -q "$source_dir" "$INFRA_DIR"
git -C "$INFRA_DIR" remote set-url origin https://github.com/Kaptajn-Kasper/infrastructure.git
use_version "$live"
# Caddy makes its own certificates here, instead of asking Let's Encrypt for the real ones
install -d /etc/infra/caddy
cat >"$AUTH_FILE" <<AUTH
{
	local_certs
}
(nonprod_auth) {
	@denied not header Authorization "Basic $(printf 'preview:ci' | base64 -w0)"
	header @denied WWW-Authenticate "Basic realm=preview"
	error @denied 401
}
AUTH
# GitHub's machine sometimes still uses these ports itself. Only this preparation waits and tries
# again; the change has to work the first time.
for _ in {1..30}; do
  in_use=$(ss -Htanp '( sport = :80 or sport = :443 )' |
    awk '$4 ~ /^(127\.0\.0\.1|0\.0\.0\.0|\*|\[::\]):/')
  [[ -n $in_use ]] || break
  echo "$in_use"
  sleep 1
done
apply || { ss -tanp '( sport = :80 or sport = :443 )'; sleep 10; apply; }
deploy_all
check_sites

step "Applying the change, ${changed:0:7}"
before=$(running)
use_version "$changed"
apply
[[ $(running) == "$before" ]] || die "applying the change restarted an app"
check_sites
for timer in infra-auto-apply infra-nightly-apply; do
  systemctl is-active -q "$timer.timer" || die "$timer.timer is not running"
done
shows status / "$changed" || die "the status page does not show the new version"
[[ $(visit status /auth.caddy -f) == "$(visit status / -f)" ]] || die "the status page shows other files"
check_live || die "the daily check finds problems on a healthy server"
systemd-analyze verify /etc/systemd/system/infra-*.{service,timer}

step "Deploying every app with the changed version"
deploy_all
check_sites

step "Deploying a broken app"
build "${apps[0]}" broken - <<DOCKERFILE
FROM ghcr.io/kaptajn-kasper/${apps[0]}:ci
CMD ["false"]
ENTRYPOINT []
DOCKERFILE
if deploy "${apps[0]}" prod "$(<"$work/${apps[0]}.broken")" </dev/null; then
  die "a broken app counted as deployed"
fi
check_sites

step "Noticing problems"
docker stop -t 1 "${apps[0]}-prod-web-1" >/dev/null
expect_problem "${apps[0]} does not answer"
docker start "${apps[0]}-prod-web-1" >/dev/null
check_sites
echo "{\"commit\":\"$changed\",\"applied_at\":1}" >/etc/infra/caddy/status/status.json
expect_problem "The server has not applied"
echo "# edited" >>"$INFRA_DIR/caddy/Caddyfile"
if apply; then die "an edit by hand in $INFRA_DIR was applied"; fi
git -C "$INFRA_DIR" checkout -q -- .

step "Applying on a server without any settings"
# No certificates can be asked for from here on
iptables -I DOCKER-USER -j DROP
rm "$AUTH_FILE"
apply
grep -q '@denied' "$AUTH_FILE" || die "no password was made for dev and preprod"
[[ $(stat -c %a "$AUTH_FILE") == 600 ]] || die "others can read the password for dev and preprod"

step "The change is safe to apply"
