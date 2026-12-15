# Mode compagnon et extension Chrome

Toutes les commandes se lancent dans PowerShell, une par une. Utilise une fenêtre PowerShell normale, pas en administrateur.

## 1. Installer (une seule fois)

```powershell
cd C:\Users\DELL\Downloads\SpeakAble-git\signaling
py -m pip install -r requirements.txt
```
Attendu : « Successfully installed » ou « Requirement already satisfied ».

## 2. Vérifier et compiler l'application

```powershell
cd C:\Users\DELL\Downloads\SpeakAble-git\app
flutter pub get
flutter analyze
flutter test
flutter build web
```
Attendu, dans l'ordre : pas d'erreur, « No issues found! », « All tests passed! », puis « Built build\web ».

## 3. Lancer le serveur

```powershell
cd C:\Users\DELL\Downloads\SpeakAble-git\signaling
py -m uvicorn signaling:app --port 8000
```
Attendu : « Uvicorn running on http://127.0.0.1:8000 ». Laisse cette fenêtre ouverte. Ctrl+C arrête le serveur.
Lance toujours le serveur après `flutter build web`, sinon l'application ne s'affiche pas.

## 4. Tester les deux utilisateurs

1. Ouvre http://127.0.0.1:8000 dans deux fenêtres Chrome.
2. Dans les deux, clique sur « Companion mode (Google Meet) » et écris le même code, par exemple TEST1.
3. Fenêtre 1 : « I am Deaf ». Fenêtre 2 : « I am hearing ».
4. Les deux affichent « Connected. The other person is here. »
5. Envoie un message dans chaque sens : il s'affiche en grand de l'autre côté, avec « delivered » chez toi.
6. Refais le test avec un autre code dans une autre fenêtre : les messages ne se mélangent pas.

## 5. Charger l'extension Chrome

1. Ouvre chrome://extensions et active « Mode développeur » en haut à droite.
2. Clique sur « Charger l'extension non empaquetée ».
3. Choisis le dossier C:\Users\DELL\Downloads\SpeakAble-git\extension
4. Épingle SpeakAble AI avec l'icône puzzle, ouvre Google Meet, puis clique sur l'icône SpeakAble AI : le panneau s'ouvre à droite.
5. Écris le code de la session et choisis « I am hearing ». L'autre personne utilise l'application.

Le panneau est indépendant de Meet. Il ne lit ni les vidéos ni les sous-titres de la réunion.

## 6. Utiliser la reconnaissance de Salma

L'application démarre en mode SIMULATION. Dans le mode compagnon, côté « I am Deaf », clique sur « Change », désactive SIMULATION et vérifie l'adresse.

L'adresse par défaut est écrite à un seul endroit : app\lib\config.dart. Pour la changer sans modifier le code :
```powershell
flutter build web --dart-define=API_URL=https://nouvelle-adresse
```

Si la reconnaissance échoue seulement dans le navigateur, vérifie le CORS de l'API :
```powershell
curl.exe -i -X OPTIONS "https://reprimand-same-domestic.ngrok-free.dev/recognition/predict" -H "Origin: http://127.0.0.1:8000" -H "Access-Control-Request-Method: POST" -H "Access-Control-Request-Headers: ngrok-skip-browser-warning"
```
Attendu : une ligne `access-control-allow-origin`. Sinon, Salma doit ajouter ceci à son API :
```python
from fastapi.middleware.cors import CORSMiddleware
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])
```

## 7. Deux ordinateurs différents

L'adresse 127.0.0.1 ne marche que sur ton ordinateur. Pour une autre personne, expose ton serveur :
```powershell
ngrok http 8000
```
Elle ouvre l'adresse https affichée. Dans l'extension, cette adresse se met dans « Connection settings ».
Arrête ngrok après la démonstration : toute personne qui connaît l'adresse et le code peut rejoindre une session.
