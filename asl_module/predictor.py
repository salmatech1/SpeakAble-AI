
from asl_module.detector import HandDetector
from asl_module.preprocessing import preprocess_landmarks
from asl_module.classifier import ASLClassifier

class ASLPredictor:

    def __init__(self, hand_model_path, classifier_model_path):
        self.detector = HandDetector(hand_model_path)
        self.classifier = ASLClassifier(classifier_model_path)

    def predict(self, image_rgb):
        landmarks, handedness = self.detector.detect(image_rgb)

        if landmarks is None:
            return {
                "success": False,
                "prediction": None,
                "confidence": None,
                "message": "Aucune main détectée"
            }

        features = preprocess_landmarks(landmarks, handedness)

        prediction, confidence = self.classifier.predict(features)

        return {
            "success": True,
            "prediction": prediction,
            "confidence": confidence,
            "message": "Signe détecté avec succès"
        }

    def close(self):
        self.detector.close()
