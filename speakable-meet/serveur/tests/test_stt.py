"""Run from the serveur folder:  py -m unittest discover tests
(needs: pip install -r requirements.txt httpx)"""
import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent.parent))

from fastapi.testclient import TestClient

import stt


class FakeRecognizer:
    """Says "hello" after 2 chunks of sound and "hello everyone" after 3."""

    def __init__(self):
        self.chunks = 0

    def AcceptWaveform(self, chunk):
        assert isinstance(chunk, bytes) and len(chunk) == 8192
        self.chunks += 1
        return self.chunks == 3

    def PartialResult(self):
        return json.dumps({"partial": "hello" if self.chunks >= 2 else ""})

    def Result(self):
        self.chunks = 0
        return json.dumps({"text": "hello everyone"})


class SpeechToTextTest(unittest.TestCase):
    def setUp(self):
        self.original = stt.new_recognizer
        stt.new_recognizer = FakeRecognizer
        self.client = TestClient(stt.app)

    def tearDown(self):
        stt.new_recognizer = self.original

    def test_health(self):
        self.assertTrue(self.client.get("/health").json()["ok"])

    def test_partial_then_sentence(self):
        sound = bytes(8192)  # 4096 samples of 16-bit silence, as the extension sends
        with self.client.websocket_connect("/stt") as socket:
            socket.send_bytes(sound)              # nothing new: no message
            socket.send_bytes(sound)
            self.assertEqual(socket.receive_json(), {"partial": "hello"})
            socket.send_bytes(sound)
            self.assertEqual(socket.receive_json(), {"text": "hello everyone"})

    def test_noise_words_are_not_sent(self):
        self.assertTrue(stt.is_noise("huh"))
        self.assertTrue(stt.is_noise("huh huh the"))
        self.assertTrue(stt.is_noise(""))
        self.assertFalse(stt.is_noise("thank you"))

        class Noisy(FakeRecognizer):
            def Result(self):
                self.chunks = 0
                return json.dumps({"text": "huh"})
        stt.new_recognizer = Noisy
        with self.client.websocket_connect("/stt") as socket:
            for _ in range(3):
                socket.send_bytes(bytes(8192))
            self.assertEqual(socket.receive_json(), {"partial": "hello"})
            # "huh" at the end of the sentence is dropped: the next message
            # is the partial of the following sentence, not {"text": "huh"}.
            socket.send_bytes(bytes(8192))
            socket.send_bytes(bytes(8192))
            self.assertEqual(socket.receive_json(), {"partial": "hello"})

    def test_missing_model_is_reported(self):
        def broken():
            raise RuntimeError("Speech model missing: run  py modele.py")
        stt.new_recognizer = broken
        from starlette.websockets import WebSocketDisconnect
        with self.client.websocket_connect("/stt") as socket:
            with self.assertRaises(WebSocketDisconnect) as error:
                socket.receive_json()
        self.assertEqual(error.exception.code, 1011)


if __name__ == "__main__":
    unittest.main()
