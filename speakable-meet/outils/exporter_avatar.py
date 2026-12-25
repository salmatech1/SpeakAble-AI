"""Puts the hand animations made on Kaggle into the extension.

    python outils/exporter_avatar.py dossier_modeles

dossier_modeles: the folder from the Kaggle notebook (modeles.zip unzipped),
with avatar.json (word signs) and/or lettres.json (real alphabet hand shapes).
Writes extension/models/avatar.json; the 3D hands then sign these words and
use these hand shapes, with no server.
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "serveur"))
from vocabulaire import VOCABULARY  # noqa: E402

OUT = ROOT / "extension" / "models" / "avatar.json"


def export(folder, out=OUT):
    folder = Path(folder)
    data = {"fps": 30, "words": {}, "letters": {}}
    for name in ("avatar.json", "lettres.json"):
        path = folder / name
        if path.exists():
            data.update({k: v for k, v in json.loads(path.read_text()).items() if v})
            print(f"read {path}")
    data["vocabulary"] = {sign: VOCABULARY[sign] for sign in data["words"] if sign in VOCABULARY}
    out.write_text(json.dumps(data, separators=(",", ":")))
    print(f"{len(data['words'])} word signs, {len(data['letters'])} letters -> {out}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit(__doc__)
    export(sys.argv[1])
