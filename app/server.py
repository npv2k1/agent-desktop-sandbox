import asyncio
import os
import secrets
from pathlib import Path

from aiohttp import BasicAuth, WSMsgType, web

from bridge import Bridge


async def proxy(ws, reader, writer):
    async def download():
        while chunk := await reader.read(65536):
            await ws.send_bytes(chunk)

    async def upload():
        async for frame in ws:
            if frame.type != WSMsgType.BINARY:
                break
            writer.write(frame.data)
            await writer.drain()

    tasks = [asyncio.create_task(fn()) for fn in (upload, download)]
    try:
        await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
    finally:
        for task in tasks:
            task.cancel()
        await asyncio.gather(*tasks, return_exceptions=True)


async def vnc(request):
    ws = web.WebSocketResponse(protocols=("binary",), compress=False)
    reader, writer = await asyncio.open_connection("127.0.0.1", 5900)
    try:
        await ws.prepare(request)
        await proxy(ws, reader, writer)
    finally:
        writer.close()
        await ws.close()
    return ws


async def health(request):
    try:
        reader, writer = await asyncio.wait_for(asyncio.open_connection("127.0.0.1", 5900), 2)
        try:
            if await asyncio.wait_for(reader.readexactly(4), 2) != b"RFB ":
                raise web.HTTPServiceUnavailable()
        finally:
            writer.close()
    except (OSError, EOFError):
        raise web.HTTPServiceUnavailable()
    return web.json_response({"status": "ok"})


def create_app(token, password, assets="/usr/share/novnc"):
    if min(len(token), len(password)) < 16 or token == password:
        raise ValueError("Use distinct credentials of at least 16 characters each")
    bearer = ("Bearer " + token).encode()
    basic = BasicAuth("agent", password).encode().encode()
    bridge = Bridge()

    @web.middleware
    async def authenticate(request, handler):
        origin = request.headers.get("Origin")
        trusted = os.getenv("PUBLIC_ORIGIN") or f"{request.scheme}://{request.host}"
        if origin and origin != trusted:
            raise web.HTTPForbidden()
        if request.path == "/health":
            return await handler(request)
        mcp = request.path == "/mcp"
        supplied = request.headers.get("Authorization", "").encode()
        if not secrets.compare_digest(supplied, bearer if mcp else basic):
            challenge = "Bearer" if mcp else 'Basic realm="Desktop"'
            raise web.HTTPUnauthorized(headers={"WWW-Authenticate": challenge})
        if not mcp and request.path in ("/websockify", "/control") and origin != trusted:
            raise web.HTTPForbidden()
        return await handler(request)

    async def control(request):
        if request.headers.get("X-Desktop-Control") != "1":
            raise web.HTTPForbidden()
        action = request.query.get("action")
        async with bridge.lock:
            if action in ("pause", "resume"):
                bridge.paused = action == "pause"
            return web.json_response({"paused": bridge.paused})

    async def viewer(request):
        return web.FileResponse(Path(__file__).with_name("desktop.html"),
            headers={"Content-Security-Policy": "frame-ancestors 'none'", "Cache-Control": "no-store"})

    async def cleanup(app):
        await bridge.close()

    app = web.Application(middlewares=[authenticate], client_max_size=4 * 1024**2)
    app.on_cleanup.append(cleanup)
    app.add_routes([web.post("/mcp", bridge.handle), web.delete("/mcp", bridge.handle),
                    web.get("/health", health), web.get("/desktop", viewer),
                    web.get("/websockify", vnc), web.post("/control", control)])
    for folder in ("core", "vendor"):
        app.router.add_static("/" + folder, Path(assets) / folder)
    return app


if __name__ == "__main__":
    web.run_app(create_app(os.environ.pop("MCP_TOKEN"), os.environ.pop("DESKTOP_PASSWORD")),
                port=8080, access_log=None)
