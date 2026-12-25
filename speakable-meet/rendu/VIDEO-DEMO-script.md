# Vidéo de démonstration (moins de 3 minutes)

Matériel : ton ordinateur avec l'extension, et Salma dans la réunion (autre PC ou téléphone).
Enregistrement de l'écran : touche Windows + Alt + R (Xbox Game Bar) pour démarrer et arrêter, ou OBS Studio.
Parle en anglais (texte ci-dessous). Mets la vidéo sur YouTube en « Non répertoriée » ou « Publique », pas « Privée ».

0:00 - 0:20  Présentation (écran : la page Meet avec le panneau SpeakAble)
"Hi, we are Safae and Salma, and this is SpeakAble AI. It lets a Deaf person take part in a Google Meet call in American Sign Language, in both directions. Only the Deaf person installs one Chrome extension. The other participants use Meet normally."

0:20 - 0:40  Installation (écran : chrome://extensions)
"Installation takes one minute: load the extension in Chrome, open Meet, and the SpeakAble panel appears. No server, no account, it runs offline in the browser."

0:40 - 1:30  Lettres vers les participants (écran : ta caméra + le panneau ; puis l'écran de Salma)
Clique sur Start signing. Fais lentement H, I (ou C, A, L, L : baisse la main entre les deux L).
"I click Start signing and fingerspell letters. MediaPipe finds 21 points of my hand, and Salma's model recognizes the letter. A letter is written when it is stable, so moving between letters does not add mistakes. The message is written in my video, so everyone in the call can read it." (montrer l'écran de Salma où le texte apparaît)

1:30 - 2:20  Parole vers la personne sourde (écran : le panneau)
Clique sur Start listening. Salma dit : "Hello, how are you?"
"Now I click Start listening. SpeakAble reads the Meet live captions. Salma's sentence appears with her name, and the 3D hands fingerspell it in ASL."

2:20 - 2:50  Comment ça marche (écran : le README sur GitHub, le schéma)
"Salma trained a StandardScaler and SVM pipeline on 32,400 hand-landmark vectors: 99 percent accuracy on the test split for 24 letters. We ported it to JavaScript with MediaPipe in WebAssembly, and it gives the same answers as Python. The hands use three.js and skinned 3D hand models."

2:50 - 3:00  Fin
"Next, we want whole-word signs and tests with Deaf signers. Thank you!"

Conseils :
- Bonne lumière devant toi, main entière visible, fond simple.
- Teste une fois avant d'enregistrer. Si une lettre est fausse, Delete l'efface : tu peux le montrer.
- Coupe ce qui est trop long avec l'éditeur vidéo de Windows (Clipchamp) pour rester sous 3 minutes.
