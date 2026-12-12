"""Exercise a live bridge. Run against an isolated test desktop only."""
import asyncio
import os
from pathlib import Path

from aiohttp import BasicAuth, ClientSession

URL = "http://127.0.0.1:8080"
TOKEN = os.environ["MCP_TOKEN"]
AUTH = BasicAuth("agent", os.environ["DESKTOP_PASSWORD"])
INIT = {"protocolVersion": "2025-06-18", "capabilities": {},
        "clientInfo": {"name": "sandbox-test", "version": "1"}}


async def smoke(client, desktop):
    headers = {"Authorization": "Bearer " + TOKEN, "Accept": "application/json, text/event-stream"}

    async def rpc(method, params, status=200, notification=False):
        data = {"jsonrpc": "2.0", "method": method, "params": params}
        if not notification:
            data["id"] = 1
        async with client.post("/mcp", headers=headers, json=data) as res:
            assert res.status == status, (method, res.status, await res.text())
            if status == 200:
                if method == "initialize":
                    headers["Mcp-Session-Id"] = res.headers["Mcp-Session-Id"]
                return await res.json()

    async def tool(tool_name, **args):
        reply = await rpc("tools/call", {"name": tool_name, "arguments": args})
        result = reply["result"]
        assert not result.get("isError"), result
        return result["content"][0]["text"]

    async def control(action):
        async with client.post("/control?action=" + action, auth=AUTH,
                               headers={"Origin": URL, "X-Desktop-Control": "1"}) as res:
            assert (await res.json())["paused"] == (action == "pause")

    assert (await client.post("/mcp")).status == 401
    assert (await client.get("/desktop")).status == 401
    assert (await client.get("/desktop", auth=AUTH)).status == 200
    assert (await client.get("/core/rfb.js", auth=AUTH)).status == 200
    assert (await client.get("/websockify", auth=AUTH, headers={"Origin": "https://example.org"})).status == 403
    assert (await client.get("/mcp", headers=headers)).status == 405
    await rpc("tools/list", {}, 404)
    assert (await rpc("initialize", INIT))["result"]["serverInfo"]["name"] == "agent-desktop"
    await rpc("notifications/initialized", {}, 202, True)
    await rpc("initialize", INIT, 409)
    tools = (await rpc("tools/list", {}))["result"]["tools"]
    assert "desktop_snapshot" in {tool["name"] for tool in tools}
    await control("pause")
    assert "error" in await rpc("tools/call", {"name": "desktop_status", "arguments": {}})
    await control("resume")
    await tool("desktop_skills_get", name="desktop")
    if desktop:
        assert (await client.get("/health")).status == 200
        await tool("desktop_status")
        async with client.ws_connect("/websockify", auth=AUTH, origin=URL, protocols=("binary",)) as ws:
            assert (await ws.receive_bytes(timeout=5)).startswith(b"RFB ")
        await tool("desktop_launch", app="mousepad")
        for _ in range(20):
            await asyncio.sleep(.5)
            if "mousepad" in (await tool("desktop_list_apps")).lower():
                break
        assert "mousepad" in (await tool("desktop_snapshot", app="mousepad")).lower()
        await tool("desktop_press", app="mousepad", combo="a")
        page = Path("/workspace/browser-check.html")
        page.write_text("<title>Desktop fixture</title><button>Verify sandbox</button>")
        await tool("desktop_launch", app="firefox-esr", args=[page.as_uri()], activate=True)
        for attempt in range(25):
            await asyncio.sleep(1)
            args = {"max_depth": 30}
            if attempt % 2:
                args["app"] = "firefox-esr"
            result = await rpc("tools/call", {"name": "desktop_snapshot", "arguments": args})
            if "Verify sandbox" in str(result):
                break
        else:
            print(await tool("desktop_list_apps"))
            raise AssertionError(str(result)[:1200])
    assert (await client.delete("/mcp", headers=headers)).status == 204
    headers.pop("Mcp-Session-Id")
    await rpc("initialize", INIT)
    if desktop:
        await rpc("notifications/initialized", {}, 202, True)
        assert "mousepad" in (await tool("desktop_list_apps")).lower()
    assert (await client.delete("/mcp", headers=headers)).status == 204


async def main():
    async with ClientSession(URL) as client:
        await smoke(client, os.getenv("BRIDGE_ONLY") != "1")
    print("Smoke tests passed")


if __name__ == "__main__":
    asyncio.run(main())
