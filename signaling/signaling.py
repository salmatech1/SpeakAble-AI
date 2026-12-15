"""Connects the two people of a room. Video goes directly between them."""
from fastapi import FastAPI, WebSocket, WebSocketDisconnect

app = FastAPI()
rooms: dict[str, list[WebSocket]] = {}


@app.websocket("/ws/{room}")
async def signal(socket: WebSocket, room: str):
    await socket.accept()
    peers = rooms.setdefault(room, [])
    if len(peers) >= 2:
        await socket.close()
        return
    peers.append(socket)
    if len(peers) == 2:
        await peers[0].send_text('{"type": "peer-joined"}')
    try:
        while True:
            message = await socket.receive_text()
            for peer in peers:
                if peer is not socket:
                    await peer.send_text(message)
    except WebSocketDisconnect:
        pass
    finally:
        peers.remove(socket)
