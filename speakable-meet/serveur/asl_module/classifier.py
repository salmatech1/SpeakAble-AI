import joblib
import numpy as np
import os

class ASLClassifier:

    def __init__(self, model_path):
        if not os.path.exists(model_path):
            raise FileNotFoundError(f"Modèle introuvable : {model_path}")

        self.model = joblib.load(model_path)

    def predict(self, features):
        features = np.asarray(features, dtype=np.float32).reshape(1, -1)

        if features.shape[1] != 63:
            raise ValueError(
                "Le modèle attend exactement 63 caractéristiques."
            )

        prediction = self.model.predict(features)[0]
        probabilities = self.model.predict_proba(features)[0]
        confidence = float(np.max(probabilities))

        return str(prediction), confidence
