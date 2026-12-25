"""Hand shapes of the ASL alphabet for the avatar (fingerspelling of names).

Uses the Kaggle "ASL Alphabet" images (folders A to Z) and MediaPipe:
    python lettres.py --data /kaggle/input/asl-alphabet/asl_alphabet_train/asl_alphabet_train \
                      --model hand_landmarker.task --out /kaggle/working/modeles
Writes lettres.json: for each letter, one real hand shape (21 points), centred
on the wrist and scaled by the palm length.
"""
import argparse
import json
import random
from pathlib import Path

import numpy as np


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--data", required=True)
    parser.add_argument("--model", required=True, help="hand_landmarker.task")
    parser.add_argument("--out", required=True)
    parser.add_argument("--per-letter", type=int, default=60)
    args = parser.parse_args()

    import mediapipe as mp
    from mediapipe.tasks import python as tasks
    from mediapipe.tasks.python import vision

    detector = vision.HandLandmarker.create_from_options(vision.HandLandmarkerOptions(
        base_options=tasks.BaseOptions(model_asset_path=args.model), num_hands=1))
    letters = {}
    for letter in "ABCDEFGHIJKLMNOPQRSTUVWXYZ":
        folder = Path(args.data) / letter
        files = sorted(folder.glob("*.jpg")) + sorted(folder.glob("*.png"))
        random.Random(0).shuffle(files)
        shapes = []
        for path in files[: args.per_letter]:
            result = detector.detect(mp.Image.create_from_file(str(path)))
            if not result.hand_landmarks:
                continue
            hand = np.array([[p.x, p.y, p.z] for p in result.hand_landmarks[0]], dtype=np.float32)
            # Same hand for every letter: MediaPipe "Right", as the avatar's dominant hand.
            if result.handedness[0][0].category_name == "Left":
                hand[:, 0] = 1 - hand[:, 0]
            hand -= hand[0]
            hand /= max(float(np.linalg.norm(hand[9, :2])), 1e-3)
            shapes.append(hand)
        if not shapes:
            print(f"{letter}: no hand found")
            continue
        stack = np.stack(shapes)
        chosen = stack[np.argmin(np.linalg.norm((stack - stack.mean(axis=0)).reshape(len(stack), -1), axis=1))]
        letters[letter] = np.round(chosen, 3).tolist()
        print(f"{letter}: {len(shapes)} hands")
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    (out / "lettres.json").write_text(json.dumps({"letters": letters}))
    print(f"Saved {len(letters)} letters in {out / 'lettres.json'}")


if __name__ == "__main__":
    main()
