"""Loopback-only LiveKit signaling fault injection for the headless voice test."""
import asyncio
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


async def pipe(reader, writer):
    while data := await reader.read(65536):
        writer.write(data)
        await writer.drain()


async def main():
    clients = set()
    offline_until = 0.0
    loop = asyncio.get_running_loop()

    async def proxy(reader, writer):
        upstream = None
        tasks = []
        try:
            if loop.time() < offline_until:
                return
            remote, upstream = await asyncio.open_connection("127.0.0.1", 17880)
            clients.add(writer)
            tasks = [asyncio.create_task(pipe(reader, upstream)),
                     asyncio.create_task(pipe(remote, writer))]
            await asyncio.wait(tasks, return_when=asyncio.FIRST_COMPLETED)
        finally:
            clients.discard(writer)
            writer.close()
            if upstream:
                upstream.close()
            for task in tasks:
                task.cancel()
            await asyncio.gather(*tasks, return_exceptions=True)

    server = await asyncio.start_server(proxy, "127.0.0.1", 17882)
    async with server:
        process = await asyncio.create_subprocess_exec(
            os.getenv("GODOT", "godot"), "--headless", "--path", str(ROOT / "client-godot"),
            "res://tests/voice_chat.tscn", stdout=asyncio.subprocess.PIPE,
            stderr=asyncio.subprocess.STDOUT,
            env={**os.environ, "DP_TEST_VOICE": "1", "DP_VOICE_RECONNECT": "1"})
        passed = dropped = failed = False
        try:
            async for line in process.stdout:
                msg = line.decode(errors="replace").strip()
                print(msg, flush=True)
                if msg == "Interrupt LiveKit signaling":
                    if not clients:
                        raise RuntimeError("Start poker-server with LIVEKIT_URL=ws://127.0.0.1:17882")
                    offline_until = loop.time() + float(os.getenv("DP_SIGNAL_OUTAGE_SECONDS", "0.8"))
                    for client in tuple(clients):
                        client.transport.abort()
                    dropped = True
                passed |= msg == "LiveKit table voice OK"
                failed |= any(marker in msg for marker in (
                    "SCRIPT ERROR:", "unknown FFI handle", "native audio stream queue overflow", "failed to negotiate the publisher",
                    "track_muted for unknown track sid", "track_unmuted for unknown track sid"))
            if await process.wait() or not (dropped and passed) or failed:
                raise SystemExit(1)
        finally:
            if process.returncode is None:
                process.terminate()
                await process.wait()


if __name__ == "__main__":
    asyncio.run(asyncio.wait_for(main(), timeout=90))
