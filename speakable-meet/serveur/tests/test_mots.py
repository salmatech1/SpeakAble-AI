"""Word signs: features, model and the /mots and /avatar routes.
MediaPipe is replaced by fake landmarks, so the tests run without a camera.
Run from the serveur folder:  py -m unittest discover tests"""
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent.parent))

from fastapi.testclient import TestClient

import mots
import signes
import stt

SIGNS = ["hello", "thankyou", "yes"]


def fake_sign(k, lefty, frames=30, noise=0.004, seed=0):
    """Hands and pose of a fake sign: each sign moves the hand differently."""
    rng = np.random.default_rng(seed)
    hands, poses = [], []
    for f in range(frames):
        t = f / (frames - 1)
        angle = 2 * np.pi * k / len(SIGNS)
        wrist = np.array([0.2 + 0.15 * np.cos(angle) * t, 0.1 + 0.15 * np.sin(angle) * t])
        hand = np.zeros((21, 3), dtype=np.float32)
        hand[:, 0] = wrist[0] + np.linspace(0, 0.05 * (k + 1), 21)
        hand[:, 1] = wrist[1] - np.linspace(0, 0.1, 21)
        hand[:, :2] += rng.normal(0, noise, (21, 2))
        if lefty:
            hand[:, 0] = 1 - hand[:, 0]
        hand[:, 0] += 0.3 if not lefty else -0.3
        pose = np.array([[0.5, 0.3, 0], [0.6, 0.45, 0], [0.4, 0.45, 0], [0.65, 0.6, 0],
                         [0.35, 0.6, 0], [0.62, 0.75, 0], [0.38, 0.75, 0]], dtype=np.float32)
        hands.append([hand])
        poses.append(pose)
    return hands, np.stack(poses)


def fit_model():
    """A linear model fitted with numpy only (no scikit-learn needed)."""
    X, Y = [], []
    for k in range(len(SIGNS)):
        for n in range(20):
            hands, pose = fake_sign(k, lefty=n % 3 == 0, frames=20 + n, seed=n)
            X.append(signes.features(hands, pose))
            Y.append(np.eye(len(SIGNS))[k])
    X, Y = np.stack(X), np.stack(Y)
    mean, scale = X.mean(axis=0), X.std(axis=0) + 1e-6
    Z = (X - mean) / scale
    W = np.linalg.solve(Z.T @ Z + 10 * np.eye(Z.shape[1]), Z.T @ (Y * 20 - 10))
    return {"kind": "lr", "mean": mean, "scale": scale, "W0": W.astype(np.float32),
            "b0": np.zeros(len(SIGNS), dtype=np.float32), "labels": np.array(SIGNS)}


class FakeLandmarks:
    """Each "image" is the text "k,lefty,frame,frames"."""

    def __call__(self, data):
        k, lefty, f, frames = (int(v) for v in data.decode().split(","))
        if k < 0:
            return [], np.full((7, 3), np.nan, dtype=np.float32)
        hands, pose = fake_sign(k, bool(lefty), frames, seed=99)
        return hands[f], pose[f]


class WordsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.folder = tempfile.TemporaryDirectory()
        folder = Path(cls.folder.name)
        np.savez(folder / "mots.npz", **fit_model())
        (folder / "avatar.json").write_text(json.dumps({"fps": 30, "words": {"hello": {"frames": [1]}}}))
        (folder / "lettres.json").write_text(json.dumps({"letters": {"A": [[0, 0, 0]]}}))
        cls.saved = (mots.FOLDER, mots.decode, mots._landmarks)
        mots.FOLDER = folder
        mots.decode = lambda data: data  # the fake landmarks read the text
        mots._landmarks = FakeLandmarks()
        mots.load_model.cache_clear()
        cls.client = TestClient(stt.app)

    @classmethod
    def tearDownClass(cls):
        mots.FOLDER, mots.decode, mots._landmarks = cls.saved
        mots.load_model.cache_clear()
        cls.folder.cleanup()

    def clip(self, k, lefty, frames=24):
        return [("frames", (f"{i}.jpg", f"{k},{int(lefty)},{i},{frames}".encode(), "image/jpeg"))
                for i in range(frames)]

    def test_each_sign_right_and_left_handed(self):
        for k, sign in enumerate(SIGNS):
            for lefty in (False, True):
                answer = self.client.post("/mots/predict", files=self.clip(k, lefty)).json()
                self.assertEqual(answer["sign"], sign, (sign, lefty, answer))
                self.assertEqual(answer["status"], "confirmed")
        self.assertEqual(self.client.post("/mots/predict", files=self.clip(1, False)).json()["text"],
                         "Thank you")

    def test_no_hand(self):
        answer = self.client.post("/mots/predict", files=self.clip(-1, False)).json()
        self.assertEqual(answer["status"], "no_hand")

    def test_too_few_images(self):
        self.assertEqual(self.client.post("/mots/predict", files=self.clip(0, False, 3)).status_code, 400)

    def test_avatar_and_vocab(self):
        avatar = self.client.get("/avatar").json()
        self.assertIn("hello", avatar["words"])
        self.assertIn("A", avatar["letters"])
        self.assertEqual(self.client.get("/mots/vocab").json()["signs"], SIGNS)
        health = self.client.get("/health").json()
        self.assertTrue(health["words_model"] and health["avatar"] and health["letters"])


class DecodeTest(unittest.TestCase):
    def test_real_jpeg(self):
        from PIL import Image
        buffer = io.BytesIO()
        Image.new("RGB", (32, 24), (200, 10, 10)).save(buffer, "JPEG")
        image = mots.decode(buffer.getvalue())
        self.assertEqual(image.shape, (24, 32, 3))


if __name__ == "__main__":
    unittest.main()
