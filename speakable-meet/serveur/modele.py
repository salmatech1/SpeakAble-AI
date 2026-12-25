"""Downloads the models the first time: English speech (about 40 MB) and
MediaPipe hands and pose (about 15 MB).

Run from the serveur folder:  py modele.py
"""
import sys
import urllib.request
import zipfile
from pathlib import Path

NAME = "vosk-model-small-en-us-0.15"
URL = f"https://alphacephei.com/vosk/models/{NAME}.zip"
FOLDER = Path(__file__).parent / "model"


MEDIAPIPE = {
    "hand_landmarker.task": "https://storage.googleapis.com/mediapipe-models/hand_landmarker/hand_landmarker/float16/latest/hand_landmarker.task",
    "pose_landmarker_lite.task": "https://storage.googleapis.com/mediapipe-models/pose_landmarker/pose_landmarker_lite/float16/latest/pose_landmarker_lite.task",
}
WORDS = Path(__file__).parent / "modeles"


def mediapipe_models() -> int:
    WORDS.mkdir(exist_ok=True)
    for name, url in MEDIAPIPE.items():
        if (WORDS / name).exists():
            continue
        print(f"Downloading {name}...")
        try:
            urllib.request.urlretrieve(url, WORDS / name)
        except Exception as error:  # noqa: BLE001 - shown to the user
            print(f"Download failed: {error}")
            return 1
    print("MediaPipe models installed.")
    return 0


def main() -> int:
    if mediapipe_models():
        return 1
    if (FOLDER / "am").exists() or (FOLDER / "conf").exists():
        print("Speech model already installed.")
        return 0
    archive = Path(__file__).parent / f"{NAME}.zip"
    print(f"Downloading the speech model ({URL})...")

    def progress(blocks, size, total):
        if total > 0:
            done = min(100, blocks * size * 100 // total)
            print(f"\r  {done}%", end="", flush=True)

    try:
        urllib.request.urlretrieve(URL, archive, progress)
    except Exception as error:  # noqa: BLE001 - shown to the user
        print(f"\nDownload failed: {error}")
        return 1
    print("\nUnzipping...")
    with zipfile.ZipFile(archive) as zipped:
        zipped.extractall(Path(__file__).parent)
    (Path(__file__).parent / NAME).rename(FOLDER)
    archive.unlink()
    print("Speech model installed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
