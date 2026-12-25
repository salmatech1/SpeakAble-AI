"""Trains the SpeakAble word classifier and prepares the avatar animations.

Run in a Kaggle notebook with the competition data "asl-signs" attached:
    python train.py --data /kaggle/input/asl-signs --out /kaggle/working/modeles

Writes in --out:
    mots.npz      the classifier, as plain arrays (see signes.predict_proba)
    avatar.json   one real example of each sign, for the avatar
    rapport.txt   accuracy of each algorithm and the confusion between words
"""
import argparse
import json
import sys
import time
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
import pandas as pd

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "serveur"))
sys.path.insert(0, str(Path(__file__).resolve().parent))
import signes  # noqa: E402
from vocabulaire import VOCABULARY  # noqa: E402

KAGGLE_POSE_ROWS = signes.POSE_IDX


def load_islr(path):
    """One Kaggle parquet file -> (hands per frame, pose (F, 7, 3))."""
    data = pd.read_parquet(path, columns=["frame", "type", "landmark_index", "x", "y", "z"])
    frames = np.sort(data["frame"].unique())
    index = {frame: i for i, frame in enumerate(frames)}
    count = len(frames)
    pose = np.full((count, len(KAGGLE_POSE_ROWS), 3), np.nan, dtype=np.float32)
    left = np.full((count, 21, 3), np.nan, dtype=np.float32)
    right = np.full((count, 21, 3), np.nan, dtype=np.float32)
    rows = data["frame"].map(index).to_numpy()
    xyz = data[["x", "y", "z"]].to_numpy(dtype=np.float32)
    kind = data["type"].to_numpy()
    landmark = data["landmark_index"].to_numpy()
    for slot, target in (("left_hand", left), ("right_hand", right)):
        mask = kind == slot
        target[rows[mask], landmark[mask]] = xyz[mask]
    mask = (kind == "pose") & np.isin(landmark, KAGGLE_POSE_ROWS)
    position = {value: i for i, value in enumerate(KAGGLE_POSE_ROWS)}
    pose[rows[mask], [position[v] for v in landmark[mask]]] = xyz[mask]
    hands = [[left[f], right[f]] for f in range(count)]
    return hands, pose


def one_sample(item):
    path, sign = item
    try:
        hands, pose = load_islr(path)
        vector = signes.features(hands, pose)
        return (sign, vector, str(path)) if vector is not None else None
    except Exception:  # noqa: BLE001 - a broken file is skipped
        return None


def export_model(estimator, scaler, labels):
    from sklearn.linear_model import LogisticRegression

    model = {"mean": scaler.mean_.astype(np.float32), "scale": scaler.scale_.astype(np.float32),
             "labels": np.array(labels)}
    if isinstance(estimator, LogisticRegression):
        model.update(kind="lr", W0=estimator.coef_.T.astype(np.float32), b0=estimator.intercept_.astype(np.float32))
    else:  # MLPClassifier
        model.update(kind="mlp", layers=len(estimator.coefs_))
        for i, (w, b) in enumerate(zip(estimator.coefs_, estimator.intercepts_)):
            model[f"W{i}"], model[f"b{i}"] = w.astype(np.float32), b.astype(np.float32)
    return model


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--data", required=True, help="folder with train.csv and train_landmark_files")
    parser.add_argument("--out", required=True)
    parser.add_argument("--per-sign", type=int, default=400, help="examples per sign (more = slower)")
    args = parser.parse_args()
    data, out = Path(args.data), Path(args.out)
    out.mkdir(parents=True, exist_ok=True)

    table = pd.read_csv(data / "train.csv")
    missing = [sign for sign in VOCABULARY if sign not in set(table["sign"])]
    if missing:
        print("Signs not found in the dataset (check their names):", missing)
        print("Available:", sorted(table["sign"].unique()))
        sys.exit(1)
    table = table[table["sign"].isin(list(VOCABULARY))]
    # Random examples, at most --per-sign for each sign (works with every pandas version).
    table = table.sample(frac=1, random_state=0).groupby("sign").head(args.per_sign)
    print(f"{len(table)} examples, {table['participant_id'].nunique()} signers, {len(VOCABULARY)} signs")

    start = time.time()
    items = [(data / path, sign) for path, sign in zip(table["path"], table["sign"])]
    with ProcessPoolExecutor() as pool:
        results = [r for r in pool.map(one_sample, items, chunksize=32) if r is not None]
    paths = {str(data / p): pid for p, pid in zip(table["path"], table["participant_id"])}
    labels = sorted(VOCABULARY)
    y = np.array([labels.index(sign) for sign, _, _ in results])
    X = np.stack([vector for _, vector, _ in results])
    groups = np.array([paths[path] for _, _, path in results])
    print(f"Features ready in {time.time() - start:.0f} s: {X.shape}")

    # Test on signers never seen during training: closer to a real meeting.
    from sklearn.ensemble import RandomForestClassifier
    from sklearn.linear_model import LogisticRegression
    from sklearn.metrics import accuracy_score, confusion_matrix
    from sklearn.model_selection import GroupShuffleSplit
    from sklearn.neighbors import KNeighborsClassifier
    from sklearn.neural_network import MLPClassifier
    from sklearn.preprocessing import StandardScaler
    from sklearn.svm import SVC

    train, test = next(GroupShuffleSplit(test_size=0.2, random_state=0).split(X, y, groups))
    scaler = StandardScaler().fit(X[train])
    Xtr, Xte = scaler.transform(X[train]), scaler.transform(X[test])
    candidates = {
        "KNN": KNeighborsClassifier(n_neighbors=7),
        "Random Forest": RandomForestClassifier(n_estimators=300, n_jobs=-1, random_state=0),
        "SVM": SVC(C=10, gamma="scale"),
        "Logistic Regression": LogisticRegression(max_iter=2000, C=0.5),
        "MLP": MLPClassifier(hidden_layer_sizes=(256, 128), alpha=1e-3, max_iter=300,
                             early_stopping=True, random_state=0),
    }
    report = [f"SpeakAble word classifier - {len(labels)} signs, {len(X)} examples",
              f"Training {len(train)} / test {len(test)} (test signers never seen in training)", ""]
    scores = {}
    for name, estimator in candidates.items():
        t = time.time()
        estimator.fit(Xtr, y[train])
        scores[name] = accuracy_score(y[test], estimator.predict(Xte))
        line = f"{name:20s} accuracy {scores[name]:.3f}  ({time.time() - t:.0f} s)"
        print(line)
        report.append(line)

    # Deployed: the best model that can be stored as plain arrays.
    deployable = max(("Logistic Regression", "MLP"), key=scores.get)
    best = candidates[deployable]
    report += ["", f"Deployed model: {deployable} ({scores[deployable]:.3f})", "", "Confusion matrix (rows = true sign):"]
    matrix = confusion_matrix(y[test], best.predict(Xte))
    report.append(" " * 12 + " ".join(f"{label[:5]:>5s}" for label in labels))
    for label, row in zip(labels, matrix):
        report.append(f"{label[:11]:11s} " + " ".join(f"{v:5d}" for v in row))
    # Final model trained on everything.
    scaler = StandardScaler().fit(X)
    best.fit(scaler.transform(X), y)
    np.savez(out / "mots.npz", **export_model(best, scaler, labels))

    # Avatar: for each sign, the real example closest to the average of its class.
    avatar = {"fps": 30, "words": {}}
    for index, sign in enumerate(labels):
        members = np.where(y == index)[0]
        centre = X[members].mean(axis=0)
        chosen = members[np.argmin(np.linalg.norm(X[members] - centre, axis=1))]
        hands, pose = load_islr(results[chosen][2])
        avatar["words"][sign] = {"text": VOCABULARY[sign]["text"], "words": VOCABULARY[sign]["words"],
                                 **signes.avatar_frames(hands, pose)}
    (out / "avatar.json").write_text(json.dumps(avatar))
    (out / "rapport.txt").write_text("\n".join(report))
    print("\n".join(report[-len(labels) - 4:]))
    print(f"\nSaved in {out}: mots.npz, avatar.json, rapport.txt")


if __name__ == "__main__":
    main()
