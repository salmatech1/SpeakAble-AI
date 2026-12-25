# SpeakAble AI

**ASL in Google Meet, both ways.** A Chrome extension that lets a Deaf person take part in a normal Google Meet call. Only the Deaf person installs it; the other participants change nothing.

- **Deaf person → participants:** ASL letters fingerspelled in front of the webcam are recognized (24 letters, A to Y except J and Z) and written at the bottom of the person's own Meet video.
- **Participants → Deaf person:** Google Meet's live captions are shown in large letters and fingerspelled by two realistic 3D hands.

Everything runs in the browser: no server, no account, no API key. Letter recognition works offline.

## ➜ The final project is in [`speakable-meet/`](speakable-meet/)

- Try it: download [`speakable-meet/rendu/SpeakAble-extension-3.2.zip`](speakable-meet/rendu/SpeakAble-extension-3.2.zip), extract it, open `chrome://extensions`, turn on **Developer mode**, click **Load unpacked** and choose the `SpeakAble-extension` folder. Then open Google Meet and turn on your camera.
- How it works, model, tests and limits: [`speakable-meet/README.md`](speakable-meet/README.md)

## Team

| Person | Role |
| --- | --- |
| Salma Ezzahy | AI: letter recognition model (MediaPipe hand landmarks + StandardScaler + SVM), dataset, training, evaluation |
| Safae | Google Meet integration: Chrome extension, message in the video, captions, 3D hands, tests |

## Earlier versions (kept in this repository)

The folders at the top level are the first versions of the project: the Python AI module and API (`asl_module/`, `main.py`, `models/`, `tests/`), a Flutter mobile app (`app/`) and a WebRTC signaling server (`signaling/`). Branches `asl-module`, `mobile-frontend` and `companion-mode` keep their history. The final version replaces the mobile app and the online API with a single Chrome extension, so that nothing else has to be installed.
