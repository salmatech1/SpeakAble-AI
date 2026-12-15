"""Détection de la main et prétraitement des landmarks."""
from __future__ import annotations

import numpy as np

from .config import FEATURES_PER_HAND, NUM_COORDS, NUM_LANDMARKS

WRIST = 0
MIDDLE_FINGER_MCP = 9   # base du majeur : sert de longueur de référence


def extract_landmarks(image):
    """Détecte une main avec MediaPipe et renvoie ses 21 landmarks.

    Renvoie (landmarks, handedness) ou (None, None) si aucune main n'est détectée.
    À IMPLÉMENTER en Phase 3 (après le test de MediaPipe dans Colab).
    """
    raise NotImplementedError("Phase 3 : MediaPipe Hand Landmarker")


def preprocess_landmarks(landmarks, handedness: str | None = None) -> np.ndarray:
    """Normalise 21 landmarks (x, y, z) en un vecteur de 63 valeurs.

    1. Translation : le poignet devient l'origine (supprime l'effet de la position).
    2. Échelle : division par la distance poignet -> base du majeur
       (supprime l'effet de la distance à la caméra).
    3. Main gauche : miroir sur x, pour ramener toutes les mains vers la même
       orientation (si `handedness` == "Left").
    """
    pts = np.asarray(landmarks, dtype=np.float32)
    if pts.shape != (NUM_LANDMARKS, NUM_COORDS):
        raise ValueError(
            f"Forme attendue {(NUM_LANDMARKS, NUM_COORDS)}, reçue {pts.shape}"
        )

    pts = pts - pts[WRIST]

    scale = float(np.linalg.norm(pts[MIDDLE_FINGER_MCP]))
    if scale < 1e-6:
        raise ValueError("Landmarks dégénérés : longueur de référence nulle")
    pts = pts / scale

    if handedness == "Left":
        pts[:, 0] = -pts[:, 0]

    vec = pts.flatten()
    assert vec.shape == (FEATURES_PER_HAND,)
    return vec
