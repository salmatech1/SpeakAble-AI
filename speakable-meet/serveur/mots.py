"""Word signs: recognition from a short clip, and the avatar animations.

POST /mots/predict   several JPEG images (field "frames", about 2 seconds)
                     -> {"sign": "hello", "text": "Hello", "confidence": 0.91,
                         "status": "confirmed" | "uncertain" | "no_hand"}
GET  /mots/vocab     the signs the model knows
GET  /avatar         the avatar animations (words) and hand shapes (letters)

The files come from the training (folder ia_mots), copied into serveur/modeles:
mots.npz, avatar.json, lettres.json.
"""
import io
import json
from functools import lru_cache
from pathlib import Path

import numpy as np
from fastapi import APIRouter, File, HTTPException, UploadFile
from starlette.concurrency import run_in_threadpool

import signes
from vocabulaire import VOCABULARY

router = APIRouter()
FOLDER = Path(__file__).parent / "modeles"
CONFIRMED = 0.55  # below this probability, the sign is "uncertain"


@lru_cache(maxsize=1)
def load_model():
    path = FOLDER / "mots.npz"
    if not path.exists():
        raise HTTPException(503, "Word model missing: copy mots.npz into serveur/modeles.")
    with np.load(path, allow_pickle=False) as data:
        return {key: data[key] for key in data.files}


class Landmarks:
    """MediaPipe hands (2) and pose, run on each image of the clip."""

    def __init__(self):
        import mediapipe as mp
        from mediapipe.tasks import python as tasks
        from mediapipe.tasks.python import vision

        self.mp = mp
        self.hands = vision.HandLandmarker.create_from_options(vision.HandLandmarkerOptions(
            base_options=tasks.BaseOptions(model_asset_path=str(FOLDER / "hand_landmarker.task")),
            num_hands=2))
        self.pose = vision.PoseLandmarker.create_from_options(vision.PoseLandmarkerOptions(
            base_options=tasks.BaseOptions(model_asset_path=str(FOLDER / "pose_landmarker_lite.task"))))

    def __call__(self, rgb):
        image = self.mp.Image(image_format=self.mp.ImageFormat.SRGB, data=rgb)
        found = self.hands.detect(image)
        hands = [np.array([[p.x, p.y, p.z] for p in hand], dtype=np.float32) for hand in found.hand_landmarks]
        pose = np.full((len(signes.POSE_IDX), 3), np.nan, dtype=np.float32)
        body = self.pose.detect(image)
        if body.pose_landmarks:
            points = body.pose_landmarks[0]
            pose[:] = [[points[i].x, points[i].y, points[i].z] for i in signes.POSE_IDX]
        return hands, pose


_landmarks = None


def landmarks():
    """Created on first use; replaced in the tests by a fake one."""
    global _landmarks
    if _landmarks is None:
        _landmarks = Landmarks()
    return _landmarks


def decode(data):
    from PIL import Image
    return np.asarray(Image.open(io.BytesIO(data)).convert("RGB"))


def recognize(images):
    model = load_model()
    detect = landmarks()
    hands, poses = [], []
    for data in images:
        found, pose = detect(decode(data))
        hands.append(found)
        poses.append(pose)
    seen = sum(1 for found in hands if found)
    if seen < max(2, len(images) // 4):
        return {"sign": None, "text": None, "confidence": 0.0, "status": "no_hand"}
    vector = signes.features(hands, np.stack(poses))
    probabilities = signes.predict_proba(model, vector)
    best = int(np.argmax(probabilities))
    sign = str(model["labels"][best])
    confidence = float(probabilities[best])
    return {"sign": sign, "text": VOCABULARY.get(sign, {}).get("text", sign),
            "confidence": round(confidence, 3),
            "status": "confirmed" if confidence >= CONFIRMED else "uncertain"}


@router.post("/mots/predict")
async def predict(frames: list[UploadFile] = File(...)):
    if len(frames) < 4:
        raise HTTPException(400, "Send at least 4 images.")
    images = [await frame.read() for frame in frames[:90]]
    return await run_in_threadpool(recognize, images)


@router.get("/mots/vocab")
def vocab():
    labels = [str(v) for v in load_model()["labels"]] if (FOLDER / "mots.npz").exists() else []
    return {"signs": labels, "vocabulary": VOCABULARY}


@router.get("/avatar")
def avatar():
    data = {"fps": 30, "words": {}, "letters": {}}
    for name in ("avatar.json", "lettres.json"):
        path = FOLDER / name
        if path.exists():
            data.update({k: v for k, v in json.loads(path.read_text()).items() if v})
    return data
