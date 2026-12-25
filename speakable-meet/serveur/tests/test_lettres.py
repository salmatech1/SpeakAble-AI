"""Letters with Salma's model, in the local server.
Run from the serveur folder:  py -m unittest discover tests"""
import io
import sys
import unittest
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent.parent))

from fastapi.testclient import TestClient

import lettres_api
import stt

MODELS = Path(__file__).parent.parent / "modeles"


def jpeg(color=(200, 180, 160)):
    from PIL import Image
    buffer = io.BytesIO()
    Image.new("RGB", (64, 48), color).save(buffer, "JPEG")
    return buffer.getvalue()


class FakeLetters:
    def __call__(self, image):
        assert image.ndim == 3
        if image[0, 0, 0] < 50:  # dark image: no hand
            return {"sign": None, "confidence": None, "status": "no_hand"}
        return {"sign": "L", "confidence": 0.99, "status": "confirmed"}


class LetterRouteTest(unittest.TestCase):
    def setUp(self):
        self.saved = lettres_api._letters
        lettres_api._letters = FakeLetters()
        self.client = TestClient(stt.app)

    def tearDown(self):
        lettres_api._letters = self.saved

    def post(self, data):
        return self.client.post("/recognition/predict", files={"file": ("sign.jpg", data, "image/jpeg")})

    def test_same_answer_as_salmas_api(self):
        self.assertEqual(self.post(jpeg()).json(), {"sign": "L", "confidence": 0.99, "status": "confirmed"})

    def test_no_hand(self):
        self.assertEqual(self.post(jpeg((0, 0, 0))).json()["status"], "no_hand")

    def test_invalid_image(self):
        self.assertEqual(self.post(b"not an image").status_code, 400)


class SalmaModelTest(unittest.TestCase):
    """Salma's real model and preprocessing, on a hand made of numbers."""

    def test_model_loads_and_answers_a_letter(self):
        from asl_module.classifier import ASLClassifier
        from asl_module.preprocessing import preprocess_landmarks

        classifier = ASLClassifier(str(MODELS / "lettres_svm.pkl"))
        rng = np.random.default_rng(0)
        hand = rng.uniform(0.2, 0.8, size=(21, 3)).astype(np.float32)
        sign, confidence = classifier.predict(preprocess_landmarks(hand, "Right"))
        self.assertIn(sign, ["A", "B", "C", "L", "Y"])
        self.assertTrue(0 <= confidence <= 1)

    @unittest.skipUnless((MODELS / "hand_landmarker.task").exists(),
                         "hand_landmarker.task is downloaded by lancer-serveur.bat")
    def test_real_detection_without_hand(self):
        lettres_api._letters = None
        model = lettres_api.letters()
        try:
            answer = model(np.full((240, 320, 3), 128, dtype=np.uint8))
        finally:
            model.detector.close()
            lettres_api._letters = None
        self.assertEqual(answer["status"], "no_hand")


if __name__ == "__main__":
    unittest.main()
