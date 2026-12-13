import numpy as np
import pytest
from sklearn.ensemble import RandomForestClassifier

from asl_module.landmarks import preprocess_landmarks
from asl_module.predict import predict_sign


def fake_hand(seed=0):
    rng = np.random.default_rng(seed)
    return rng.uniform(0.1, 0.9, size=(21, 3))


def test_output_shape():
    assert preprocess_landmarks(fake_hand()).shape == (63,)


def test_translation_invariance():
    h = fake_hand()
    a = preprocess_landmarks(h)
    b = preprocess_landmarks(h + np.array([0.2, -0.1, 0.05]))
    assert np.allclose(a, b, atol=1e-5)


def test_scale_invariance():
    h = fake_hand()
    assert np.allclose(preprocess_landmarks(h), preprocess_landmarks(h * 2.5), atol=1e-5)


def test_bad_shape():
    with pytest.raises(ValueError):
        preprocess_landmarks(np.zeros((20, 3)))


def test_degenerate_hand():
    with pytest.raises(ValueError):
        preprocess_landmarks(np.zeros((21, 3)))


def test_predict_logic_with_dummy_model():
    # Modèle factice sur données aléatoires : on teste la LOGIQUE du seuil,
    # pas la qualité du modèle (aucune métrique n'est déduite de ce test).
    rng = np.random.default_rng(0)
    X = rng.normal(size=(60, 63))
    y = np.array(["A", "B", "C"] * 20)
    model = RandomForestClassifier(n_estimators=10, random_state=0).fit(X, y)

    assert predict_sign(None, model)["status"] == "no_hand"
    assert predict_sign(X[0], model, threshold=0.0)["status"] == "confirmed"
    assert predict_sign(X[0], model, threshold=1.01)["status"] == "uncertain"
