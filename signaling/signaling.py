"""Connects the two people of a room. Video goes directly between them.

/ws/{room}         video call: relays the WebRTC messages.
/companion/{code}  companion mode: relays text messages (app + Chrome extension).
"""
import json
import re
from pathlib import Path

from fastapi import FastAPI, WebSocket, WebSocketDisconnect
from fastapi.staticfiles import StaticFiles

app = FastAPI()
rooms: dict[str, list[WebSocket]] = {}


async def _send(socket: WebSocket, data: dict) -> bool:
    """Send JSON. Returns False if the other side is already gone."""
    try:
        await socket.send_json(data)
        return True
    except (RuntimeError, WebSocketDisconnect):
        return False


@app.websocket("/ws/{room}")
async def signal(socket: WebSocket, room: str):
    await socket.accept()
    peers = rooms.setdefault(room, [])
    if len(peers) >= 2:
        await socket.close()
        return
    peers.append(socket)
    if len(peers) == 2:
        await _send(peers[0], {"type": "peer-joined"})
    try:
        while True:
            message = await socket.receive_json()
            for peer in list(peers):
                if peer is not socket:
                    await _send(peer, message)
    except (RuntimeError, ValueError, WebSocketDisconnect):
        pass
    finally:
        peers.remove(socket)
        for peer in list(peers):
            await _send(peer, {"type": "peer-left"})
        if not peers and rooms.get(room) is peers:
            del rooms[room]


# Companion mode. One Deaf person and one hearing person per code. Messages are
# relayed at once and never stored.
# {code: {role: (client id, socket)}}
sessions: dict[str, dict[str, tuple[str, WebSocket]]] = {}
ROLES = ("deaf", "hearing")
MAX_TEXT = 500


@app.websocket("/companion/{code}")
async def companion(socket: WebSocket, code: str, role: str = "", id: str = ""):
    await socket.accept()
    code = code.strip().upper()
    if not re.fullmatch(r"[A-Z0-9]{4,12}", code) or role not in ROLES or not id:
        await socket.close(4400, "Invalid code or role.")
        return

    session = sessions.setdefault(code, {})
    previous = session.get(role)
    if previous and previous[0] != id:
        await socket.close(4409, "This role is already taken in this session.")
        return
    me = (id, socket)
    session[role] = me  # same id = the same person reconnecting
    if previous:
        try:
            await previous[1].close(4410, "Replaced by a new connection.")
        except RuntimeError:
            pass

    other = ROLES[1 - ROLES.index(role)]
    await _send(socket, {"type": "joined", "code": code, "peer": other in session})
    if other in session:
        await _send(session[other][1], {"type": "peer", "online": True})
    try:
        while True:
            try:
                data = json.loads(await socket.receive_text())
                text = str(data["text"]).strip()[:MAX_TEXT]
            except (ValueError, KeyError, TypeError):
                continue  # ignore anything that is not a text message
            if not text:
                continue
            peer = session.get(other)
            delivered = peer is not None and await _send(
                peer[1], {"type": "message", "from": role, "text": text})
            await _send(socket, {"type": "sent", "id": data.get("id"),
                                 "delivered": delivered})
    except (RuntimeError, WebSocketDisconnect):
        pass
    finally:
        if session.get(role) is me:
            del session[role]
            if other in session:
                await _send(session[other][1], {"type": "peer", "online": False})
        if not session and sessions.get(code) is session:
            del sessions[code]


# Also serves the built web app ("flutter build web").
web = Path(__file__).parent.parent / "app" / "build" / "web"
if web.exists():
    app.mount("/", StaticFiles(directory=web, html=True))
