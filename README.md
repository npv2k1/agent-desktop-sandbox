# Agent Desktop Sandbox

[![Desktop CI and release](https://github.com/npv2k1/agent-desktop-sandbox/actions/workflows/ci.yml/badge.svg)](https://github.com/npv2k1/agent-desktop-sandbox/actions/workflows/ci.yml)

Run a Linux desktop for one trusted AI agent. Connect an MCP client over HTTP and watch the same screen or take control from your browser. The model runs in your client. Desktop automation comes from [Vercel Labs’ agent-desktop](https://github.com/vercel-labs/agent-desktop).

## Start locally

Install Docker with Compose v2 and OpenSSL. Run the credential setup once in a new checkout. Save the generated credentials in a password manager.

```sh
git clone https://github.com/npv2k1/agent-desktop-sandbox.git
cd agent-desktop-sandbox
umask 077
test -e .env || printf 'MCP_TOKEN=%s\nDESKTOP_PASSWORD=%s\n' \
  "$(openssl rand -hex 32)" "$(openssl rand -hex 24)" > .env
docker compose up -d --build --wait
curl -f http://127.0.0.1:8080/health
```

To use the published multi-architecture image in place of a local build, run `DESKTOP_IMAGE=ghcr.io/npv2k1/agent-desktop-sandbox:latest docker compose up -d --pull always --no-build --wait` after creating `.env`.

Open [the desktop](http://127.0.0.1:8080/desktop) as **agent** with the `DESKTOP_PASSWORD` from `.env`. Click **Take control** to wait for the current tool call to finish and block new calls. **Resume agent** returns the viewer to read-only mode. Closing the tab leaves a paused agent paused.

## Connect an agent

Use Streamable HTTP with a bearer token. For example, clients supporting this JSON format and environment interpolation can use the following configuration. Load `MCP_TOKEN` into the client's environment separately.

```json
{
  "mcpServers": {
    "desktop": {
      "url": "http://127.0.0.1:8080/mcp",
      "headers": { "Authorization": "Bearer ${MCP_TOKEN}" }
    }
  }
}
```

Ask your agent to open Mousepad with `desktop_launch`, inspect it with `desktop_snapshot` and type a short note. The default browser is Firefox ESR. Launch it with `desktop_launch` using `{"app":"firefox-esr","args":["https://example.org"]}`. Thunar and XFCE Terminal are included. Chromium is also installed, but it failed to start under the GitHub runners’ Docker configuration. Use Firefox on restricted hosts.

The bridge uses `agent-desktop mcp --headed` so the agent can focus windows inside the virtual display. It returns JSON responses and supports one active MCP session. Clients must retain the `Mcp-Session-Id` from initialization. A second initialization returns HTTP 409 until the first client sends DELETE to `/mcp` or the five-minute idle lease expires. Initialize again after HTTP 404. Disconnecting leaves the desktop running. A tool timeout after 90 seconds resets the bridge session. Check the desktop before repeating actions.

## Deployment and storage

- The Compose file binds port 8080 to host loopback. For remote access, use an SSH tunnel or a TLS reverse proxy that forwards Authorization and WebSocket upgrades. Set `PUBLIC_ORIGIN` to the exact external origin, e.g. `https://desktop.example.org` without a trailing slash.
- Optional `RESOLUTION` defaults to `1600x900`. Recreate the service after editing `.env` with `docker compose up -d --force-recreate --wait`.
- Named volumes persist `/home/agent` and `/workspace`. Stop with `docker compose down`. Restarting preserves saved files and profiles. Save open documents before restarting.
- Treat MCP and viewer credentials as shell access. Run one container per trust boundary. Anyone with desktop access can inspect the shared user's files and processes. Pausing blocks MCP tool calls but cannot stop previously launched programs. Use an isolated VM for untrusted work. Never mount the Docker socket or personal credentials.

## Development environment

The published image includes the development tools. Recreate an existing desktop after pulling the new image. Toolchains live outside the home volume, so an existing home directory won't hide them.

| Area | Included |
| --- | --- |
| JavaScript | Node.js LTS, npm, NVM and native build dependencies for node-gyp |
| Python | Python 3.10, pip and uv. The desktop bridge uses Debian's separate system Python. |
| Compilers | Rust stable, Cargo, rustup, Go, GCC, G++, Make and CMake |
| Source control | Git, Git LFS, GitHub CLI and OpenSSH |
| Containers | Docker CLI, Buildx, Compose, kubectl, Helm and Minikube |
| Shell and networking | Fish, Neovim, Bash, curl, wget, tmux, jq, ripgrep and Tailscale |

Run `docker compose exec desktop bash` to open an interactive shell. Use `nvm install <version>` to add Node versions. Keep project dependencies in the workspace because changes under `/opt` disappear when the container is replaced.

### Docker-in-Docker and Tailscale

For a trusted Linux development host with `/dev/net/tun`, use the following commands after creating `.env` as above.

```sh
export COMPOSE_FILE=compose.yaml:compose.dev.yaml
export DESKTOP_IMAGE=ghcr.io/npv2k1/agent-desktop-sandbox:latest
docker compose up -d --pull always --no-build --wait
docker compose exec desktop docker info
```

This opt-in configuration adds NET_ADMIN and TUN to the desktop and runs a **privileged** Docker daemon in a separate container. Use it on a dedicated VM. The daemon shares a Unix socket and `/workspace` with the desktop. Host Docker credentials and the host Docker socket are unnecessary. Published ports of nested containers belong to the `dind` service. Increase the Docker host's memory budget before starting Minikube.

Tailscale stays offline until you start the daemon and complete authentication. To enable it in the dev configuration, run the following in the same terminal.

```sh
docker compose exec -d -u root desktop tailscaled
docker compose exec -u root desktop tailscale up --operator=agent
docker compose exec desktop tailscale status
```

### SSH and VS Code

SSH is off by default. In the dev configuration, install your public key and start the key-only service. The host port binds to loopback. Restart the daemon after recreating the desktop.

```sh
docker compose exec -T desktop sh -c 'umask 077; mkdir -p ~/.ssh; cat >> ~/.ssh/authorized_keys' < ~/.ssh/id_ed25519.pub
docker compose exec -d -u root desktop start-sshd
ssh -p 2222 agent@127.0.0.1
```

Open this repository in VS Code with **Dev Containers: Reopen in Container**. Create `.env` first. The Dev Container uses the development configuration, mounts the checkout at `/workspace` and requests `npv2k1.theme-dracula-gray` and `ms-azuretools.vscode-docker`. Only use a checkout you trust. The agent can read and modify its contents.

Microsoft's [VS Code Server license](https://code.visualstudio.com/license/server) restricts redistribution. The Dev Container installs the official server locally using the supplied feature. For plain Compose, eligible users can run `docker compose exec desktop install-vscode-server` and then `docker compose exec desktop code-server --help`. No editor port is exposed automatically.

## Architecture

```mermaid
flowchart TD
    A[MCP client] -->|Bearer token| B[Python aiohttp bridge]
    B -->|stdio| C[agent-desktop mcp]
    C -->|AT-SPI and X11| D[XFCE on Xvfb]
    U[Browser] -->|Basic auth| B
    B -->|noVNC WebSocket| V[Loopback x11vnc]
    V --> D
    D --> P[(Home and workspace)]
```

## CI and releases

GitHub Actions builds and exercises the image on native AMD64 and ARM64 runners. Pull requests run tests only. On pushes to main, the publish job combines tested images into `ghcr.io/npv2k1/agent-desktop-sandbox:latest` and a full `sha-<commit>` tag. Push a tag such as `v0.1.0` for a versioned image. Registry access depends on the GitHub package visibility.

To reproduce CI locally, use a dedicated Compose project. The test removes its own volumes on exit.

```sh
docker build -t desktop-test .
DESKTOP_IMAGE=desktop-test bash tests/ci.sh
```

## License

[Apache License 2.0](LICENSE). Bundled third-party packages retain their own licenses.
