"""Builds entrainement_kaggle.ipynb from the Python files, so the notebook
always contains the same code as the server. Run: python fabriquer_carnet.py"""
import json
from pathlib import Path

HERE = Path(__file__).parent
SERVER = HERE.parent / "serveur"


def code(source):
    return {"cell_type": "code", "metadata": {}, "execution_count": None, "outputs": [],
            "source": source.splitlines(keepends=True)}


def text(source):
    return {"cell_type": "markdown", "metadata": {}, "source": source.splitlines(keepends=True)}


def write_file(path, name):
    return code(f"%%writefile {name}\n" + Path(path).read_text())


cells = [
    text("# SpeakAble AI - entraînement des signes de mots et de l'avatar\n\n"
         "1. Ce carnet doit être ouvert dans Kaggle avec deux données ajoutées (bouton « Add Input ») :\n"
         "   - la compétition **asl-signs** (Google - Isolated Sign Language Recognition) : accepte d'abord ses règles sur la page de la compétition ;\n"
         "   - le jeu de données **ASL Alphabet** (grassknoted/asl-alphabet).\n"
         "2. Active Internet dans « Settings » (pour installer MediaPipe).\n"
         "3. Clique sur « Run All ». À la fin, télécharge **modeles.zip** depuis l'onglet Output.\n"),
    code("import os\nfor root in sorted(os.listdir('/kaggle/input')):\n    print(root, os.listdir(os.path.join('/kaggle/input', root))[:6])"),
    write_file(SERVER / "signes.py", "signes.py"),
    write_file(SERVER / "vocabulaire.py", "vocabulaire.py"),
    write_file(HERE / "train.py", "train.py"),
    write_file(HERE / "lettres.py", "lettres.py"),
    text("## Signes de mots : reconnaissance + avatar\nCompare KNN, Random Forest, SVM, Logistic Regression et MLP, puis enregistre le meilleur modèle exportable."),
    code("!python train.py --data /kaggle/input/asl-signs --out /kaggle/working/modeles --per-sign 400"),
    text("## Alphabet : formes de la main pour l'épellation de l'avatar"),
    code("!pip install -q mediapipe\n"
         "!wget -q -O hand_landmarker.task https://storage.googleapis.com/mediapipe-models/hand_landmarker/hand_landmarker/float16/latest/hand_landmarker.task\n"
         "import glob\n"
         "alphabet = sorted(glob.glob('/kaggle/input/**/asl_alphabet_train/A', recursive=True))\n"
         "folder = os.path.dirname(alphabet[-1]) if alphabet else ''\n"
         "print('Alphabet folder:', folder)\n"
         "!python lettres.py --data \"{folder}\" --model hand_landmarker.task --out /kaggle/working/modeles"),
    code("!cd /kaggle/working && rm -f modeles.zip && zip -r modeles.zip modeles && ls -la modeles\n"
         "print(open('/kaggle/working/modeles/rapport.txt').read())"),
]
notebook = {"cells": cells, "metadata": {"kernelspec": {"name": "python3", "display_name": "Python 3", "language": "python"},
                                          "language_info": {"name": "python"}}, "nbformat": 4, "nbformat_minor": 5}
(HERE / "entrainement_kaggle.ipynb").write_text(json.dumps(notebook, indent=1, ensure_ascii=False))
print("entrainement_kaggle.ipynb written")
