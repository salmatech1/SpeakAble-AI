# Architecture du module AI/ML

1. Image capturée.
2. Détection de la main (MediaPipe Hand Landmarker).
3. Extraction des 21 landmarks (x, y, z).
4. Normalisation : poignet = origine, division par la distance poignet -> base du majeur,
   miroir pour la main gauche.
5. Vecteur de 63 valeurs (une main).
6. Classifieur scikit-learn (KNN / Random Forest / SVM, comparés sur des mesures réelles).
7. Score de confiance (predict_proba) et seuil.
8. Résultat : `{modality, sign, confidence, status}` avec status dans
   `confirmed`, `uncertain`, `no_hand`.

## Gestion des mains
- V1 : une main (63 valeurs).
- Si extension à deux mains : 126 valeurs, blocs fixes gauche/droite, zéros pour une main
  absente, plus un indicateur de présence par main.
- Aucune main détectée : pas de prédiction, statut `no_hand`.

## Hors périmètre V1
Signes dynamiques (J, Z, mots), Eye Tracking.
