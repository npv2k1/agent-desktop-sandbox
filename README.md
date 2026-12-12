# Agent Desktop Sandbox

A self-hosted Linux desktop for AI agents. The goal is to start one container, connect an MCP client, and watch or take over the same desktop from a browser.

**Status** — Planning. This repository contains the design and MVP roadmap. There is no runnable image yet.

## How it will work

```mermaid
flowchart TD
    A[MCP client] -->|Streamable HTTP| B[Authenticated MCP bridge]
    B -->|stdio| C[agent-desktop mcp]
    C -->|AT-SPI and X11| D[XFCE on Xvfb]
    U[User browser] -->|HTTPS| V[noVNC]
    V --> W[x11vnc]
    W --> D
    D --> P[(Persistent home and workspace)]
```

The bridge will forward tool calls to [Vercel Labs' agent-desktop](https://github.com/vercel-labs/agent-desktop). The agent can inspect the accessibility tree, interact with elements by reference, and use screenshots when an application exposes too little information.

The first release will support one active controller per container. Disconnecting a client should leave applications running. Restarting the container should preserve files and browser profiles stored in volumes.

## MVP roadmap

- [ ] Start Ubuntu 24.04, Xvfb, XFCE, D-Bus and AT-SPI under a dedicated desktop user.
- [ ] Verify that agent-desktop can read and interact with Chromium and a native editor on the same display.
- [ ] Expose authenticated MCP at `/mcp` and a readiness check at `/health`.
- [ ] Serve authenticated noVNC at `/desktop` and let the user pause agent input before taking control.
- [ ] Add Docker Compose with persistent storage and a single loopback-bound port.
- [ ] Test reconnects, restarts, unauthorized requests and concurrent control attempts on amd64 and arm64 before publishing images.

## Security model

Treat desktop access as shell access. Keep raw VNC private, require TLS for remote connections, and keep credentials, screenshots and clipboard contents out of logs. Avoid privileged containers and host Docker socket mounts. Use a separate environment for each trust boundary.

## License

[Apache License 2.0](LICENSE)
