# SpeakAble AI for Google Meet

A Chrome extension that lets a Deaf person take part in a Google Meet call in both directions, with ASL (American Sign Language). Only the Deaf person installs it: the other participants use Google Meet normally and install nothing.

- **Deaf person → participants.** The person fingerspells ASL letters in front of their webcam. SpeakAble recognizes each letter (24 static letters, A to Y except J and Z) and writes the message at the bottom of their own Meet video, so every participant reads it.
- **Participants → Deaf person.** SpeakAble reads Google Meet's live captions. Each sentence appears in large letters with the speaker's name, and two realistic 3D hands fingerspell it in ASL.

Everything runs inside the extension: no server, no Python, no account, no API key. Letter recognition works offline.

## Try it (2 minutes)

1. Download `rendu/SpeakAble-extension-3.2.zip` from this repository and extract it.
2. In Chrome, open `chrome://extensions` and turn on **Developer mode** (top right).
3. Click **Load unpacked** and choose the `SpeakAble-extension` folder.
4. Open https://meet.google.com, start a meeting and turn on your camera. The SpeakAble panel appears on the right.
5. **Start signing**: sign a letter (for example B: flat hand, thumb across the palm) and hold it still for about a second. A second person in the call sees "B" in your video.
6. **Start listening**: the second person says "Hello" in English; the 3D hands spell H-E-L-L-O.

## How it works

```
Webcam ─► camera.js (replaces getUserMedia) ─► photo every ~0.2 s
          │                                      │
          │                                      ▼
          │                         offscreen page: MediaPipe Hand Landmarker (WebAssembly)
          │                         21 hand points ─► Salma's preprocessing ─► StandardScaler + SVM (RBF)
          │                                      │
          ▼                                      ▼
  Meet video with the message  ◄──  panel.js: letter kept after 3 identical photos

Meet live captions ─► captions.js ─► gloss.js (words to sign) ─► avatar.js: two skinned 3D hands (three.js)
```

| Part | Files | Technology |
| --- | --- | --- |
| Letter recognition | `extension/recognizer.js`, `lettres.js`, `models/` | MediaPipe Tasks Vision (WASM), SVM exported from scikit-learn to JSON |
| Message in the video | `extension/camera.js` | MediaStreamTrackProcessor / Generator, OffscreenCanvas |
| Meet captions | `extension/captions.js` | MutationObserver-free polling of the `role="region"` captions area |
| Signing hands | `extension/avatar.js`, `alphabet.js`, `models/hands/` | three.js r159, WebXR generic hand models (MIT) |
| Model training (Salma) | `serveur/asl_module/`, `serveur/modeles/` | Python, MediaPipe, scikit-learn |
| Tools | `outils/exporter_lettres.py`, `outils/exporter_avatar.py` | Convert the trained models for the extension |
| Optional advanced mode | `serveur/`, `ia_mots/` | FastAPI local server, Vosk speech recognition, word-sign training notebook for Kaggle |

## The letter model

- Dataset: ASL Alphabet (Kaggle). 32,400 feature vectors of 63 values (21 hand points × x, y, z), relative to the wrist, scaled by the palm size, mirrored for left hands.
- Model: scikit-learn Pipeline, StandardScaler + SVC with RBF kernel (C = 10, gamma = "scale", probability = True). Confidence threshold: 70 %.
- Accuracy reported by Salma: 99.03 % on the test split (random 80/20 split) and 99.41 % on all 32,400 vectors. These are not tests on new signers and cameras.
- The JavaScript version gives the same answers as the Python model: same letter on 400/400 test cases covering the 24 letters, probabilities within 0.00001 (`tests_extension`).

## Tests

```
node --test tests_extension/extension.test.js
```

7 tests: letter model compared with scikit-learn, StandardScaler, preprocessing, captions reading, sign selection, alphabet. The optional server has 14 Python tests (`tester.bat`). End-to-end tests were run in Chrome with a fake Meet page (a real hand photo as the camera, simulated captions).

## Limits

- J and Z are moving letters and are not recognized.
- Google Meet has no public captions API: SpeakAble reads the captions area of the page, which Google may change.
- Captions must be in English for the ASL fingerspelling.
- Whole-word signs need animations trained with the Kaggle notebook (`ia_mots`); without them the hands fingerspell every word.

## Team

- **Salma Ezzahy**: AI, letter recognition model (MediaPipe + SVM), dataset and training.
- **Safae**: Google Meet integration, Chrome extension, 3D hands, tests.

ENSAM Casablanca. Third-party licences: see `extension/CREDITS.md`.
