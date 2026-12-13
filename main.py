
import io
from pathlib import Path

import numpy as np
from PIL import Image, UnidentifiedImageError
from fastapi import FastAPI, UploadFile, File, HTTPException
from fastapi.middleware.cors import CORSMiddleware

from asl_module.predictor import ASLPredictor

# Chemins des modèles
BASE_DIR = Path(__file__).resolve().parent
MODEL_DIR = BASE_DIR / "models"

# Charger le prédicteur
predictor = ASLPredictor(
    hand_model_path=str(MODEL_DIR / "hand_landmarker.task"),
    classifier_model_path=str(MODEL_DIR / "svm_asl_model_proba.pkl")
)

# Créer l'application
app = FastAPI(
    title="SpeakAble AI API",
    description="API de reconnaissance des signes ASL",
    version="1.0.0"
)

# Configuration CORS
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"]
)

@app.get("/")
def home():
    return {"message": "SpeakAble AI API is running"}

@app.post("/recognition/predict")
async def predict(file: UploadFile = File(...)):
    try:
        contents = await file.read()
        image = Image.open(io.BytesIO(contents)).convert("RGB")
        image_rgb = np.array(image)

    except (UnidentifiedImageError, OSError):
        raise HTTPException(
            status_code=400,
            detail="Fichier image invalide."
        )

    result = predictor.predict(image_rgb)

    if not result["success"]:
        return {
            "sign": None,
            "confidence": None,
            "status": "no_hand"
        }

    confidence = result["confidence"]

    return {
        "sign": result["prediction"],
        "confidence": round(confidence, 4),
        "status": "confirmed" if confidence >= 0.70 else "uncertain"
    }
