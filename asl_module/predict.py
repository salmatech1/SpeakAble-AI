"""Prédiction d'un signe à partir d'un vecteur de landmarks normalisé."""
from __future__ import annotations

import numpy as np

from .config import CONFIDENCE_THRESHOLD, MODALITY


def predict_sign(features, model, threshold: float = CONFIDENCE_THRESHOLD) -> dict:
    """Prédit un signe et applique le seuil de confiance.

    `model` : classifieur scikit-learn entraîné, avec predict_proba et classes_.
    `features` : vecteur de 63 valeurs, ou None si aucune main n'a été détectée.

    Statuts possibles : "no_hand", "confirmed", "uncertain".
    """
    if features is None:
        return {"modality": MODALITY, "sign": None,
                "confidence": 0.0, "status": "no_hand"}

    x = np.asarray(features, dtype=np.float32).reshape(1, -1)
    proba = model.predict_proba(x)[0]
    best = int(np.argmax(proba))
    confidence = float(proba[best])
    sign = str(model.classes_[best])

    if confidence >= threshold:
        return {"modality": MODALITY, "sign": sign,
                "confidence": confidence, "status": "confirmed"}
    return {"modality": MODALITY, "sign": None,
            "confidence": confidence, "status": "uncertain"}
