
import numpy as np

def preprocess_landmarks(landmarks, handedness):
    landmarks = landmarks.copy()

    # Placer le poignet à l'origine
    landmarks = landmarks - landmarks[0]

    # Normaliser la taille
    scale = np.linalg.norm(landmarks[9])

    if scale > 0:
        landmarks = landmarks / scale

    # Harmoniser les mains gauches et droites
    if handedness == "Left":
        landmarks[:, 0] *= -1

    # Retourner 63 caractéristiques
    return landmarks.flatten()
