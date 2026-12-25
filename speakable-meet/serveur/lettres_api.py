"""Letter recognition (Salma's model), inside the SpeakAble local server.

Same route and same answers as Salma's API, so the extension works the same:
POST /recognition/predict   one image, field "file"
  -> {"sign": "L", "confidence": 0.99, "status": "confirmed" | "uncertain"}
  -> {"sign": null, "confidence": null, "status": "no_hand"}

Uses Salma's code without changes (folder asl_module) and her model
(modeles/lettres_svm.pkl, the 24-letter model). No hosting, Colab or ngrok needed any more.
"""
import io
from pathlib import Path

import numpy as np
from fastapi import APIRouter, File, HTTPException, UploadFile
from starlette.concurrency import run_in_threadpool

router = APIRouter()
FOLDER = Path(__file__).parent / "modeles"


class Letters:
    """Salma's pipeline: hand detection, preprocessing, SVM."""

    def __init__(self):
        from asl_module.classifier import ASLClassifier
        from asl_module.config import CONFIDENCE_THRESHOLD
        from asl_module.detector import HandDetector
        from asl_module.preprocessing import preprocess_landmarks

        self.detector = HandDetector(str(FOLDER / "hand_landmarker.task"))
        self.classifier = ASLClassifier(str(FOLDER / "lettres_svm.pkl"))
        self.preprocess = preprocess_landmarks
        self.threshold = CONFIDENCE_THRESHOLD

    def __call__(self, image_rgb):
        landmarks, handedness = self.detector.detect(image_rgb)
        if landmarks is None:
            return {"sign": None, "confidence": None, "status": "no_hand"}
        sign, confidence = self.classifier.predict(self.preprocess(landmarks, handedness))
        return {"sign": sign, "confidence": round(confidence, 4),
                "status": "confirmed" if confidence >= self.threshold else "uncertain"}


_letters = None


def letters():
    """Created on first use; replaced in the tests."""
    global _letters
    if _letters is None:
        if not (FOLDER / "lettres_svm.pkl").exists():
            raise HTTPException(503, "Letter model missing: serveur/modeles/lettres_svm.pkl")
        _letters = Letters()
    return _letters


def decode(data):
    from PIL import Image, UnidentifiedImageError
    try:
        return np.asarray(Image.open(io.BytesIO(data)).convert("RGB"))
    except (UnidentifiedImageError, OSError):
        raise HTTPException(400, "Invalid image file.")


@router.post("/recognition/predict")
async def predict(file: UploadFile = File(...)):
    image = decode(await file.read())
    model = letters()
    return await run_in_threadpool(model, image)
