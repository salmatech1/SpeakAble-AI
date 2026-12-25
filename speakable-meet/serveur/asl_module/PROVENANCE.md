Code de Salma, copie sans modification de sa livraison finale
(SpeakAble_AI_FINAL_DELIVERY.zip, dossier SpeakAble_AI_PACKAGE/asl_module) :
detection de la main (detector.py), points de la main (landmarks.py),
pretraitement (preprocessing.py), classifieur (classifier.py), prediction
(predictor.py) et configuration (config.py).

Modeles :
- serveur/modeles/lettres_svm.pkl : modele 24 lettres de Salma
  (svm_asl_model_24_letters.pkl, Pipeline StandardScaler + SVC RBF, A-I et K-Y).
- serveur/modeles/lettres_svm_5_lettres.pkl : ancien modele (A, B, C, L, Y),
  garde pour l'historique (svm_asl_model_proba.pkl).
L'extension utilise le meme modele 24 lettres, converti par
outils/exporter_lettres.py (extension/models/lettres_svm.json).
