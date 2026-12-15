"""Run from the signaling folder:  python -m unittest discover tests
(needs: pip install -r requirements.txt httpx)"""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

from fastapi.testclient import TestClient
from starlette.websockets import WebSocketDisconnect

import signaling


def url(code, role, client):
    return f"/companion/{code}?role={role}&id={client}"


class CompanionTest(unittest.TestCase):
    def setUp(self):
        self.client = TestClient(signaling.app)

    def join(self, code, role, client):
        return self.client.websocket_connect(url(code, role, client))

    def test_messages_both_ways(self):
        with self.join("ABCD", "deaf", "1") as deaf:
            self.assertEqual(deaf.receive_json(),
                             {"type": "joined", "code": "ABCD", "peer": False})
            with self.join("abcd", "hearing", "2") as hearing:  # case ignored
                self.assertTrue(hearing.receive_json()["peer"])
                self.assertEqual(deaf.receive_json(), {"type": "peer", "online": True})

                deaf.send_json({"id": 1, "text": " CAB "})
                self.assertEqual(hearing.receive_json(),
                                 {"type": "message", "from": "deaf", "text": "CAB"})
                self.assertEqual(deaf.receive_json(),
                                 {"type": "sent", "id": 1, "delivered": True})

                hearing.send_json({"id": 7, "text": "Salut é"})
                self.assertEqual(deaf.receive_json()["text"], "Salut é")
                self.assertTrue(hearing.receive_json()["delivered"])
            self.assertEqual(deaf.receive_json(), {"type": "peer", "online": False})
            deaf.send_json({"id": 2, "text": "alone"})
            self.assertFalse(deaf.receive_json()["delivered"])
        self.assertEqual(signaling.sessions, {})

    def test_sessions_are_isolated(self):
        with self.join("ROOM1", "deaf", "1") as d1, self.join("ROOM1", "hearing", "2") as h1, \
             self.join("ROOM2", "deaf", "3") as d2, self.join("ROOM2", "hearing", "4") as h2:
            for socket in (d1, h1, d2, h2):
                socket.receive_json()
            d1.receive_json(), d2.receive_json()  # peer online
            d1.send_json({"id": 1, "text": "one"})
            d2.send_json({"id": 1, "text": "two"})
            # Each hearing person gets only the message of their own session.
            self.assertEqual(h1.receive_json()["text"], "one")
            self.assertEqual(h2.receive_json()["text"], "two")

    def test_role_taken_and_bad_code(self):
        for path, code in ((url("ABCD", "deaf", "9"), 4409), (url("A", "deaf", "9"), 4400),
                           (url("ABCD", "other", "9"), 4400)):
            with self.join("ABCD", "deaf", "1") as first:
                first.receive_json()
                with self.client.websocket_connect(path) as second:
                    with self.assertRaises(WebSocketDisconnect) as error:
                        second.receive_json()
                self.assertEqual(error.exception.code, code)

    def test_same_person_can_reconnect(self):
        with self.join("ABCD", "deaf", "1") as old:
            old.receive_json()
            with self.join("ABCD", "deaf", "1") as new:
                self.assertEqual(new.receive_json()["type"], "joined")
                with self.assertRaises(WebSocketDisconnect) as error:
                    old.receive_json()
                self.assertEqual(error.exception.code, 4410)

    def test_bad_data_is_ignored(self):
        with self.join("ABCD", "deaf", "1") as deaf:
            deaf.receive_json()
            for bad in ("not json", "[]", "3", "{}", '{"text": "  "}'):
                deaf.send_text(bad)
            deaf.send_json({"id": 5, "text": "x" * 900})
            self.assertEqual(deaf.receive_json()["id"], 5)


class VideoCallTest(unittest.TestCase):
    def test_join_relay_leave_and_return(self):
        client = TestClient(signaling.app)
        with client.websocket_connect("/ws/demo") as first:
            for sdp in ("one", "two"):  # the second person leaves, then returns
                with client.websocket_connect("/ws/demo") as second:
                    self.assertEqual(first.receive_json(), {"type": "peer-joined"})
                    first.send_json({"type": "offer", "sdp": sdp})
                    self.assertEqual(second.receive_json()["sdp"], sdp)
                    second.send_json({"type": "text", "text": "CAB"})
                    self.assertEqual(first.receive_json()["text"], "CAB")
                self.assertEqual(first.receive_json(), {"type": "peer-left"})
        self.assertEqual(signaling.rooms, {})


if __name__ == "__main__":
    unittest.main()
