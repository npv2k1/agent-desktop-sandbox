#!/bin/bash
set -euo pipefail
export COMPOSE_PROJECT_NAME="sandbox-test-$$"
export MCP_TOKEN="$(openssl rand -hex 32)"
export DESKTOP_PASSWORD="$(openssl rand -hex 24)"
trap 'docker compose logs --tail=100; docker compose down -v' EXIT
docker compose up -d --no-build --wait --wait-timeout 120
docker compose exec -T desktop test -w /run/user/1000
docker compose exec -T desktop bash -s < tests/dev.sh
if [[ ${TEST_VIEWER:-false} == true ]]; then node tests/viewer.cjs; fi
docker compose exec -T desktop /usr/bin/python3 - < tests/smoke.py
docker compose exec -T desktop sh -c 'echo saved > /workspace/probe && touch ~/probe'
docker compose up -d --no-build --force-recreate --wait --wait-timeout 120
docker compose exec -T desktop sh -c 'test -f ~/probe && grep -qx saved /workspace/probe'
docker compose exec -T desktop bash -ec 'python3 --version; node --version; rustc --version; go version; git --version'
