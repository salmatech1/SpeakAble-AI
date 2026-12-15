# SpeakAble AI : lancer et tester

## Lancer

Double-clique sur `lancer.bat`. Il compile l'application, lance le serveur et ouvre http://127.0.0.1:8000.
Laisse la fenêtre noire ouverte. Ctrl+C arrête le serveur.

## Tests automatiques

Double-clique sur `tester.bat`. Attendu à la fin : « TOUS LES TESTS SONT REUSSIS ».

## Tests à la main

### 1. Deux utilisateurs
1. Ouvre http://127.0.0.1:8000 dans deux fenêtres Chrome côte à côte.
2. Dans les deux : « Companion mode (Google Meet) », code TEST1.
3. Fenêtre 1 : « I am Deaf ». Fenêtre 2 : « I am hearing ». Attendu : « Connected. The other person is here. »
4. Envoie un message dans chaque sens. Attendu : il s'affiche en grand de l'autre côté, avec « delivered » chez toi.

### 2. Reconnaissance des signes (l'API de Salma doit être lancée)
1. Côté « I am Deaf », clique sur « Change », désactive SIMULATION et vérifie l'adresse.
2. « Camera on », montre A, B, C, L ou Y, puis « Capture sign » et « Add ».
3. Mode automatique : active « Automatic letters ». Chaque lettre confirmée par l'API s'ajoute seule.
   Pour une lettre double (LL), baisse la main puis refais le signe.

Une photo est envoyée à l'API à chaque capture, ou en continu tant que « Automatic letters » est activé. L'application n'enregistre pas ces photos.

### 3. Extension Chrome avec Google Meet
1. Ouvre chrome://extensions et active « Mode développeur ».
2. « Charger l'extension non empaquetée », puis choisis le dossier `extension`.
3. Ouvre Google Meet et clique sur l'icône SpeakAble AI (icône puzzle) : le panneau s'ouvre à droite.
4. Code TEST1, « I am hearing ». Ferme d'abord la fenêtre qui utilisait déjà ce rôle.

Le panneau est indépendant de Meet : il ne lit ni les vidéos ni les sous-titres.

### 4. Appel vidéo intégré
1. Dans deux fenêtres : « Video call », même nom de salle, un rôle chacune.
2. Ferme une fenêtre puis reviens dans la salle. Attendu : l'appel reprend.

## Changer l'adresse de l'API de Salma

Pour un essai : bouton « Change » dans l'application. Pour toujours : une seule ligne dans `app\lib\config.dart`.

Si la reconnaissance échoue seulement dans le navigateur, Salma doit autoriser l'application (CORS) dans son API :
```python
from fastapi.middleware.cors import CORSMiddleware
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])
```

L'application envoie la photo en POST sur `/recognition/predict`, champ `file`, et attend :
```json
{"modality": "asl_static_sign", "sign": "A", "confidence": 0.92, "status": "confirmed"}
```
`status` vaut `confirmed`, `uncertain` ou `no_hand`.

## Deux ordinateurs différents

127.0.0.1 ne marche que sur ton ordinateur. Pour l'autre personne, lance `ngrok http 8000` dans une autre fenêtre et donne-lui l'adresse https affichée. Dans l'extension, elle se met dans « Connection settings ».
Arrête ngrok après la démonstration : toute personne qui connaît l'adresse et le code peut rejoindre une session.
