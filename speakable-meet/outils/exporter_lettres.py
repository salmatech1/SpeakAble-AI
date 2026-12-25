"""Converts Salma's letter model (scikit-learn SVC, .pkl) for the extension.

    python outils/exporter_lettres.py chemin/vers/modele.pkl

Accepts an RBF SVC (probability=True), alone or in a Pipeline
StandardScaler -> SVC (the 24-letter model). Writes
extension/models/lettres_svm.json: the scaler (mean, scale), the support
vectors, coefficients and probability parameters, so the extension computes
the same letter and the same confidence as Salma's API, offline.

Options:
  --float32     the API turns the 63 values into float32 first (her 24-letter
                classifier.py does); the extension then does the same.
  --threshold   confidence threshold for "confirmed" (default 0.70).
"""
import json
import sys
from pathlib import Path

import joblib
import numpy as np

OUT = Path(__file__).resolve().parent.parent / "extension" / "models" / "lettres_svm.json"


def export(model_path, out=OUT, float32=False, threshold=0.70):
    model = joblib.load(model_path)
    scaler = None
    if hasattr(model, "steps"):
        steps = [step for _, step in model.steps if step not in (None, "passthrough")]
        names = [type(step).__name__ for step in steps]
        if names == ["StandardScaler", "SVC"]:
            scaler, model = steps
        elif names == ["SVC"]:
            model = steps[0]
        else:
            raise SystemExit(f"Unsupported pipeline {names}: expected StandardScaler then SVC.")
    if model.kernel != "rbf" or not model.probability:
        raise SystemExit("Expected an RBF SVC trained with probability=True.")
    data = {
        "classes": [str(c) for c in model.classes_],
        "gamma": float(model._gamma),
        "n_support": model.n_support_.astype(int).tolist(),
        "support_vectors": np.round(model.support_vectors_, 6).tolist(),
        "dual_coef": np.round(model._dual_coef_, 8).tolist(),
        "intercept": model._intercept_.tolist(),
        "prob_a": model._probA.tolist(),
        "prob_b": model._probB.tolist(),
        "threshold": threshold,
        "float32": float32,
        "source": Path(model_path).name,
    }
    if scaler is not None:
        mean = scaler.mean_ if scaler.with_mean else np.zeros(scaler.n_features_in_)
        scale = scaler.scale_ if scaler.with_std else np.ones(scaler.n_features_in_)
        data["scaler"] = {"mean": mean.tolist(), "scale": scale.tolist()}
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps(data, separators=(",", ":")))
    print(f"{'scaler + ' if scaler is not None else ''}{len(data['classes'])} letters ({' '.join(data['classes'])}), "
          f"{len(data['support_vectors'])} support vectors -> {out}")


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) != 1:
        raise SystemExit(__doc__)
    threshold = 0.70
    for option in sys.argv[1:]:
        if option.startswith("--threshold="):
            threshold = float(option.split("=", 1)[1])
    export(args[0], float32="--float32" in sys.argv, threshold=threshold)
