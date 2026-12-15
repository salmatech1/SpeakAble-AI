# SpeakAble AI

**An AI-powered assistive communication application.**

SpeakAble AI aide les personnes qui ne peuvent pas communiquer oralement : la caméra
reconnaît un **vocabulaire limité de signes ASL statiques**, les convertit en texte,
puis en parole (Text-to-Speech), avec une aide facultative à la formulation via Gemini.

> V1 : signes isolés uniquement (pas une traduction complète de la langue des signes).

## Équipe
| Personne | Responsabilité | Branche |
|---|---|---|
| Salma | Module AI / Machine Learning | `asl-module` |
| Safae | Application (interface, TTS, historique, Gemini) | `mobile-frontend` |

## Architecture du module AI
Image → MediaPipe Hand Landmarker → 21 landmarks (63 valeurs) → normalisation →
classifieur scikit-learn → confiance → seuil → signe reconnu ou « incertain ».

## Structure
```
asl_module/   code Python du module AI (config, landmarks, predict, train, evaluate)
app/          application (partie de Safae)
notebooks/    notebooks Colab (légers : la logique reste dans asl_module/)
data/         données de landmarks (les images brutes ne sont pas versionnées)
models/       modèles entraînés
tests/        tests unitaires (pytest)
docs/         documentation technique
```

## État d'avancement
- [x] Structure du dépôt
- [ ] Phase 2 : environnement Colab + MediaPipe
- [ ] Phase 3 : détection et normalisation des landmarks
- [ ] Phase 4 : données
- [ ] Phase 5 : entraînement (KNN, Random Forest, SVM)
- [ ] Phase 6 : prédiction
- [ ] Phase 7 : évaluation
- [ ] Phase 8 : intégration

Aucun résultat n'est annoncé tant qu'il n'a pas été mesuré.

## Tests
```
pip install -r requirements.txt
python -m pytest
```

## Licences
À compléter : licence du dataset utilisé, licence de MediaPipe, licence du projet.
