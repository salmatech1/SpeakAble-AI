
# SpeakAble AI - ASL Recognition Module

## Description
Module de reconnaissance des lettres ASL A, B, C, L et Y.

## Architecture
- detector.py : détection des mains avec MediaPipe.
- preprocessing.py : extraction et normalisation des 63 caractéristiques.
- classifier.py : classification avec SVM.
- predictor.py : pipeline complet de prédiction.
- models/ : modèles pré-entraînés.

## Résultat
Modèle SVM entraîné sur le dataset ASL Alphabet.
