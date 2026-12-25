# SpeakAble AI for Google Meet (version 3.2)

Seule la personne sourde installe SpeakAble : une extension Chrome, et rien d'autre (pas de Python, pas de serveur, pas de Colab). Les autres participants utilisent Google Meet normalement.

## Ce que fait SpeakAble

Personne sourde vers participants :
- « Start signing » : la personne signe des lettres ASL devant sa caméra, une à la fois. Le modèle de Salma (MediaPipe + StandardScaler + SVM) reconnaît 24 lettres (A à Y, sauf J et Z, qui sont des lettres en mouvement), directement dans l'extension, hors ligne.
- Le message s'écrit en bas de la vidéo de la personne sourde : tous les participants le voient dans Meet.

Participants vers personne sourde :
- « Start listening » : SpeakAble active les sous-titres de Google Meet (CC) et les lit. La reconnaissance vocale est donc celle de Google, en anglais, sans rien à installer.
- La phrase s'affiche en grand avec le nom de la personne qui parle, et deux mains 3D réalistes la signent : l'alphabet ASL pour chaque mot, et les signes de mots entiers quand leurs animations sont installées (voir plus bas).
- Les articles (the, a), le verbe « to be » et les bruits (uh, huh) ne sont pas signés.

## Installation pour le jury (2 minutes)

1. Télécharger et extraire `SpeakAble-extension-3.2.zip`.
2. Ouvrir Google Chrome et taper `chrome://extensions` dans la barre d'adresse.
3. Activer « Mode développeur » (en haut à droite).
4. Cliquer sur « Charger l'extension non empaquetée » et choisir le dossier `SpeakAble-extension`.
5. Ouvrir https://meet.google.com, démarrer ou rejoindre une réunion, allumer la caméra. Le panneau SpeakAble apparaît à droite.

Les réglages par défaut sont les bons. Le fichier `INSTALLATION.txt`, dans le dossier de l'extension, donne les mêmes étapes et le test.

## Architecture

| Partie | Dossier | Technologie | Rôle |
| --- | --- | --- | --- |
| Extension Chrome | extension | JavaScript | Panneau dans Meet, texte dans la vidéo, lecture des sous-titres |
| Reconnaissance des lettres | extension/recognizer.js, lettres.js, models | MediaPipe Tasks (WebAssembly), SVM de Salma | Hors ligne, dans une page cachée de l'extension (offscreen) |
| Mains 3D | extension/avatar.js, alphabet.js, models/hands | three.js, modèles de mains WebXR | Signe les phrases entendues |
| Outils | outils | Python | Convertit le modèle de Salma (.pkl) et les animations Kaggle pour l'extension |
| Mode avancé (facultatif) | serveur, ia_mots | Python, FastAPI, Vosk | Ancienne écoute par serveur local, signes de mots par la caméra, entraînement Kaggle |

## Le modèle des lettres (Salma)

- 24 lettres statiques : A B C D E F G H I K L M N O P Q R S T U V W X Y.
- Données : ASL Alphabet (Kaggle), 32 400 vecteurs de 63 valeurs (21 points de la main x 3).
- Modèle : Pipeline StandardScaler + SVC noyau RBF (C = 10, gamma = scale, probability = True). Seuil de confiance : 70 %.
- Résultats donnés par Salma : 99,03 % de précision sur le jeu de test (20 % des données, séparation aléatoire) et 99,41 % sur l'ensemble des 32 400 vecteurs. Comme le dit son rapport, ces mesures ne remplacent pas un test avec de nouvelles personnes et de nouvelles caméras.

L'extension donne le même résultat que le code Python de Salma : vérifié sur 400 cas couvrant les 24 lettres (même lettre à chaque fois, confiance identique à 0,00001 près) et sur une vraie photo de main passée par la caméra de Chrome (lettre B dans les deux cas ; la confiance diffère un peu, 75 % et 77 %, car l'image de la caméra est compressée en JPEG).

## Mettre à jour le modèle des lettres de Salma

Quand Salma envoie un nouveau modèle (par exemple 24 lettres, fichier .pkl) :

```
python outils/exporter_lettres.py chemin\vers\le_modele.pkl --float32
```

Cela remplace `extension/models/lettres_svm.json`. Ensuite : chrome://extensions → flèche « Actualiser » de SpeakAble. Le panneau affiche les lettres connues (« Letters known by the model »).
Le modèle doit être un SVC scikit-learn (noyau RBF, probability=True), seul ou précédé d'un StandardScaler, entraîné sur les 63 valeurs de `asl_module/preprocessing.py`. `--float32` reproduit le classifier.py de Salma, qui convertit les valeurs en float32. Le modèle 24 lettres est déjà installé. Si Salma a changé ce prétraitement, il faut aussi adapter `preprocess()` dans `extension/lettres.js`.

## Ajouter les signes de mots entiers aux mains 3D

Quand le carnet Kaggle a donné `modeles.zip` (avatar.json, lettres.json) :

```
python outils/exporter_avatar.py dossier_de_modeles_zip_extrait
```

Les mains signent alors les 24 mots de réunion (hello, thank you, yes...) au lieu de les épeler, et utilisent les formes de main de vrais signeurs pour l'alphabet.

### Entraîner les modèles sur Kaggle (Salma)

1. Crée un compte sur kaggle.com et vérifie ton numéro de téléphone (nécessaire pour activer Internet dans un carnet).
2. Ouvre la compétition « Google - Isolated Sign Language Recognition » (asl-signs) et accepte ses règles (bouton « Join » ou « I understand and accept »).
3. Kaggle → « Create » → « New Notebook » → « File » → « Import Notebook » : choisis `ia_mots/entrainement_kaggle.ipynb`.
4. À droite, « Add Input » : ajoute la compétition asl-signs, puis le jeu de données « ASL Alphabet » (grassknoted).
5. « Settings » → active « Internet ».
6. « Run All ». Compte environ 15 à 30 minutes.
7. À la fin, onglet « Output » : télécharge `modeles.zip`.
8. Extrais-le et copie son contenu (mots.npz, avatar.json, lettres.json, rapport.txt) dans `serveur/modeles`.

`rapport.txt` donne la précision de chaque algorithme (KNN, Random Forest, SVM, Logistic Regression, MLP), mesurée sur des personnes jamais vues pendant l'entraînement, et la matrice de confusion. Ces chiffres sont utiles pour la présentation.


## Mode avancé : serveur local (facultatif)

L'ancien fonctionnement reste disponible : options de l'extension → « Advanced: SpeakAble local server ». Il faut alors lancer `lancer-serveur.bat` (Python). Il ajoute la reconnaissance de signes de mots par la caméra (« Sign a word ») et l'écoute par Vosk, au lieu des sous-titres de Meet. `tester.bat` lance les tests du serveur.

## Tests

- Extension (sans navigateur, Node.js) : `node --test tests_extension/extension.test.js` (7 tests : modèle des lettres comparé au code de Salma sur 400 cas, normalisation StandardScaler, prétraitement, sous-titres, choix des signes, alphabet).
- Serveur (mode avancé) : `tester.bat` (14 tests).
- De bout en bout, dans Chrome, avec une fausse page Meet : caméra montrant une vraie main (lettre B reconnue, texte reçu dans la vidéo du participant), sous-titres simulés (phrase lue, épelée par les mains).

## Limites connues

- J et Z sont des lettres en mouvement : elles ne sont pas reconnues (24 lettres sur 26).
- Google Meet n'a pas d'API publique pour ses sous-titres : SpeakAble lit la zone « Captions » de la page. Si Google change sa page, cette lecture devra être adaptée (captions.js).
- Les sous-titres de Meet doivent être en anglais (Meet : Plus d'options › Paramètres › Sous-titres).
- Écrire le texte dans la vidéo passe par l'extension (camera.js), pas par une API officielle de Google.
- Les signes de mots entiers demandent les animations du carnet Kaggle ; sans elles, les mains épellent chaque mot.

## Nouveautés de la version 3.2

- Lettres plus fiables : une lettre n'est écrite que si elle est reconnue dans 3 photos de suite (les formes de main entre deux lettres sont ignorées). Photos plus nettes (640 px) et plus fréquentes. Le panneau dit « Seen: B... Hold it » puis « Written: B ».
- Si MediaPipe se trompe de main (gauche/droite) et que le modèle hésite, l'autre main est aussi essayée.
- Sous-titres : SpeakAble ne clique plus plusieurs fois sur le bouton CC (cela pouvait les éteindre) ; il reconnaît le bouton actuel de Meet (« Turn on live captions ») et attend que quelqu'un parle.
- README.md en anglais, page Devpost et script de la vidéo de démonstration (dossier rendu).

## Nouveautés de la version 3.1

- Modèle 24 lettres de Salma intégré dans l'extension (avant : A, B, C, L, Y). La normalisation StandardScaler de son modèle est reproduite dans lettres.js ; outils/exporter_lettres.py accepte son Pipeline.
- Serveur (mode avancé) : code asl_module mis à jour avec la livraison finale de Salma, modèle 24 lettres dans serveur/modeles/lettres_svm.pkl (l'ancien modèle est gardé : lettres_svm_5_lettres.pkl).
- Tests mis à jour : 7 tests pour l'extension, 14 pour le serveur.

## Nouveautés de la version 3.0

- Plus rien à installer à part l'extension : reconnaissance des lettres dans l'extension (MediaPipe pour navigateur + modèle de Salma converti), écoute par les sous-titres de Google Meet.
- L'avatar (personnage) est remplacé par deux mains 3D réalistes, à la demande du professeur.
- Les phrases entendues s'enchaînent au lieu de s'interrompre ; les mains accélèrent si beaucoup de texte arrive.
- Le nom de la personne qui parle est affiché.
- Page d'options simplifiée, avec un mode d'emploi.
- Tests automatiques de l'extension (tests_extension).
- Le serveur Python reste disponible en mode avancé.
- three.min.js est remplacé par three-hands.js (même three.js r159, avec le chargeur de modèles 3D).
