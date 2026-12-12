"""Single-controller, JSON response mode for MCP Streamable HTTP."""
import asyncio
import json
import secrets
from time import monotonic

from aiohttp import web

LEASE = 300


class Bridge:
    def __init__(self):
        self.lock = asyncio.Lock()
        self.process = None
        self.session = None
        self.last_call = 0
        self.paused = False

    async def close(self):
        process, self.process = self.process, None
        self.session = None
        if process and process.returncode is None:
            process.stdin.close()
            try:
                await asyncio.wait_for(process.wait(), 2)
            except TimeoutError:
                process.kill()
                await process.wait()

    async def start(self):
        self.process = await asyncio.create_subprocess_exec(
            "agent-desktop", "mcp", "--headed", stdin=asyncio.subprocess.PIPE,
            stdout=asyncio.subprocess.PIPE, limit=32 * 1024 * 1024,
        )
        self.session = secrets.token_urlsafe(32)

    async def exchange(self, data):
        self.process.stdin.write(json.dumps(data, allow_nan=False).encode() + b"\n")
        await self.process.stdin.drain()
        if "id" not in data:
            return None
        while True:
            reply = json.loads(await self.process.stdout.readline())
            if "id" in reply:
                if reply["id"] != data["id"]:
                    raise ValueError("Unexpected RPC id")
                return reply

    async def handle(self, request):
        sid = request.headers.get("Mcp-Session-Id")
        data = None if request.method == "DELETE" else await parse(request)
        async with self.lock:
            if self.session and monotonic() - self.last_call > LEASE:
                await self.close()
            if data and data["method"] == "initialize":
                if self.session:
                    raise web.HTTPConflict(text="Desktop already in use")
                await self.start()
            elif not sid or not secrets.compare_digest(sid.encode(), (self.session or "").encode()):
                raise web.HTTPNotFound(text="Initialize a new session")
            if data is None:
                await self.close()
                return web.Response(status=204)
            if self.paused and data["method"] == "tools/call":
                return web.json_response({"jsonrpc": "2.0", "id": data["id"],
                    "error": {"code": -32000, "message": "Human control active"}})
            try:
                reply = await asyncio.wait_for(self.exchange(data), 90)
            except (TimeoutError, ValueError, OSError):
                await self.close()
                raise web.HTTPBadGateway(text="MCP process unavailable. Reinitialize.")
            self.last_call = monotonic()
            if reply is None:
                return web.Response(status=202)
            headers = {}
            if data["method"] == "initialize":
                if "error" in reply:
                    await self.close()
                else:
                    headers["Mcp-Session-Id"] = self.session
            return web.json_response(reply, headers=headers)


async def parse(request):
    if request.content_type != "application/json":
        raise web.HTTPUnsupportedMediaType()
    try:
        data = await request.json()
    except (ValueError, UnicodeError):
        raise web.HTTPBadRequest()
    if not isinstance(data, dict) or data.get("jsonrpc") != "2.0":
        raise web.HTTPBadRequest()
    method = data.get("method")
    if not isinstance(method, str) or method.startswith("notifications/") != ("id" not in data):
        raise web.HTTPBadRequest()
    return data
