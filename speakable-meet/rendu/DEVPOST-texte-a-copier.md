# Texte de la page Devpost (à copier-coller, en anglais)

Project name: SpeakAble AI
Tagline (one line): ASL in Google Meet, both ways: fingerspelled letters appear in your video, and 3D hands sign what others say. Only the Deaf person installs one Chrome extension.
Track: Healthcare & Environmental (people's wellbeing: accessibility for Deaf people)
Built with: javascript, python, chrome-extension, mediapipe, scikit-learn, three.js, webassembly, google-meet

---

## Inspiration
Video calls are everywhere at school and at work, but a Deaf person who signs often cannot follow or join the conversation unless an interpreter is there. Existing tools ask every participant to install something or to use a special platform. We wanted something that works in a normal Google Meet call, where only the Deaf person installs one extension and everyone else changes nothing.

## What it does
SpeakAble AI adds a panel inside Google Meet with two directions:
- **Deaf person → participants:** the person fingerspells ASL letters in front of the webcam. SpeakAble recognizes 24 letters (A to Y, except J and Z, which move) and writes the message at the bottom of the person's own video. Every participant reads it, without installing anything.
- **Participants → Deaf person:** SpeakAble reads Google Meet's live captions. Each sentence appears in large letters with the speaker's name, and two realistic 3D hands fingerspell it in ASL.

Everything runs locally in the browser: no server, no account, no API key, and letter recognition works offline.

## How we built it
- **AI model (Salma):** MediaPipe Hand Landmarker gives 21 hand points per image. We normalize them (relative to the wrist, scaled by palm size, mirrored for left hands) into 63 features and trained a scikit-learn pipeline (StandardScaler + SVM with RBF kernel) on the Kaggle ASL Alphabet dataset: 32,400 feature vectors, 24 classes, 99.03 % accuracy on the test split.
- **In the browser:** we run MediaPipe in WebAssembly inside an offscreen page of the extension, and we re-implemented the SVM prediction in JavaScript (one-against-one votes and libsvm probability coupling). It gives the same letter as the Python model on 400/400 test cases. A letter is written only after 3 identical predictions in a row, so the hand shapes between two letters are ignored.
- **Message in the video:** the extension replaces the camera stream that Meet receives with a copy that has the message drawn on it (MediaStreamTrackProcessor and Generator).
- **Signing hands:** three.js with two skinned 3D hand models; each ASL letter is a hand pose of 21 points, and the bones of the model are placed on those points.
- **Captions:** a content script reads Meet's live captions area and sends only the new words to the hands.

## Challenges we ran into
- Hosting the model was the first plan, but free hosting failed and a Colab + ngrok server changes address and stops. We moved the whole pipeline into the extension, so the jury and users install only one thing.
- Making JavaScript give exactly the same answers as scikit-learn, including the StandardScaler and the probability estimates.
- Google Meet has no public API for its video or captions, so we had to work with the camera stream and the page itself.
- Mirror images and left/right hands confused the model at first; we fixed the preprocessing and the camera photos.

## Accomplishments that we're proud of
- A real two-way conversation in a normal Meet call, with nothing to install for the hearing participants.
- The same accuracy in the browser as in Python, offline.
- Realistic 3D hands instead of a cartoon avatar, after feedback from our professor.

## What we learned
Computer vision with hand landmarks, training and validating an SVM, porting a model from Python to JavaScript, Chrome Manifest V3 extensions (content scripts, offscreen documents, media streams), and 3D animation with three.js.

## What's next for SpeakAble AI
- Whole-word signs (hello, thank you, yes...) for the 3D hands, from the word-sign training notebook we prepared for Kaggle.
- Recognizing moving letters (J, Z) and whole-word signs from the webcam.
- Testing with Deaf signers and more cameras, and publishing on the Chrome Web Store.

---

Links to add on Devpost:
- "Try it out": the GitHub repository link (public).
- Video: the YouTube link of the demo (embedding allowed).
- Team: add Salma to the project on Devpost.
