
import joblib
import numpy as np
import os
import pandas as pd

class ASLClassifier:

    def __init__(self, model_path):
        if not os.path.exists(model_path):
            raise FileNotFoundError(f"Modèle introuvable : {model_path}")

        self.model = joblib.load(model_path)

    def predict(self, features):
        features = np.asarray(features).reshape(1, -1)

        if features.shape[1] != 63:
            raise ValueError("Le modèle attend exactement 63 caractéristiques.")

        feature_names = [f"feature_{i}" for i in range(63)]
        features_df = pd.DataFrame(features, columns=feature_names)

        prediction = self.model.predict(features_df)[0]
        probabilities = self.model.predict_proba(features_df)[0]
        confidence = float(np.max(probabilities))

        return str(prediction), confidence
