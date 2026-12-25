"""Configuration centrale du module AI (vocabulaire V1 provisoire)."""

# Vocabulaire initial provisoire : signes statiques de l'alphabet ASL.
SIGN_LABELS = ["A", "B", "C", "L", "Y"]

# Classe optionnelle « aucun signe » (à confirmer lors de la collecte des données).
NOTHING_LABEL = "nothing"

NUM_LANDMARKS = 21          # points par main (MediaPipe Hand Landmarker)
NUM_COORDS = 3              # x, y, z
FEATURES_PER_HAND = NUM_LANDMARKS * NUM_COORDS  # = 63

# Seuil de confiance PROVISOIRE : sera choisi d'après des mesures réelles
# sur l'ensemble de validation (jamais fixé « au hasard » dans le rapport).
CONFIDENCE_THRESHOLD = 0.70

MODALITY = "asl_static_sign"
