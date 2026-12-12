#!/bin/bash
set -euo pipefail
export COMPOSE_PROJECT_NAME="services-test-$$"
export MCP_TOKEN="$(openssl rand -hex 32)"
export DESKTOP_PASSWORD="$(openssl rand -hex 24)"
export COMPOSE_FILE=compose.yaml:compose.dev.yaml
tmp=$(mktemp -d)
trap 'docker compose logs --tail=40; docker compose down -v; rm -rf "$tmp"' EXIT
docker compose up -d --no-build --wait --wait-timeout 120
docker compose exec -T desktop test -c /dev/net/tun
docker compose exec -T desktop docker info --format '{{.ServerVersion}}'
docker compose exec -T desktop docker run --rm hello-world
ssh-keygen -q -t ed25519 -N '' -f "$tmp/key"
docker compose exec -T desktop sh -c 'umask 077; mkdir -p ~/.ssh; cat > ~/.ssh/authorized_keys' < "$tmp/key.pub"
docker compose exec -T -d -u root desktop start-sshd
for i in {1..15}; do
    if ssh-keyscan -p 2222 -t ed25519 127.0.0.1 > "$tmp/known_hosts" 2>/dev/null; then break; fi
    sleep 1
done
ssh -o BatchMode=yes -o UserKnownHostsFile="$tmp/known_hosts" -p 2222 -i "$tmp/key" agent@127.0.0.1 'test "$(id -u)" = 1000'
