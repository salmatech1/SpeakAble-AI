"""SpeakAble local server, on the Deaf person's computer.

Speech to text (this file), word signs + avatar (mots.py) and letters with
Salma's model (lettres_api.py).

The Chrome extension sends the sound of the Google Meet tab (16 kHz, 16-bit
mono PCM). The server answers with JSON messages:
    {"partial": "hello every"}   while someone is speaking
    {"text": "hello everyone"}   at the end of a sentence

Run from the serveur folder:  py -m uvicorn stt:app --port 8770
"""
import json
from pathlib import Path

from fastapi import FastAPI, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware
from starlette.concurrency import run_in_threadpool

import lettres_api
import mots

SAMPLE_RATE = 16000
# The small English model turns noise or other languages into these words.
FILLERS = {"huh", "uh", "um", "hmm", "ah", "oh", "the", "a", "but", "and"}
MODEL_FOLDER = Path(__file__).parent / "model"

app = FastAPI(title="SpeakAble local server")
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])
app.include_router(mots.router)
app.include_router(lettres_api.router)
_model = None


def new_recognizer():
    """A Vosk recognizer. Replaced in the tests by a fake one."""
    global _model
    from vosk import KaldiRecognizer, Model, SetLogLevel

    if _model is None:
        if not MODEL_FOLDER.exists():
            raise RuntimeError("Speech model missing: run  py modele.py")
        SetLogLevel(-1)
        _model = Model(str(MODEL_FOLDER))
    return KaldiRecognizer(_model, SAMPLE_RATE)


def is_noise(text: str) -> bool:
    """True when the text only contains filler words (huh, um...)."""
    return all(word in FILLERS for word in text.lower().split())


@app.get("/health")
def health():
    words = mots.FOLDER
    return {"ok": True, "model": MODEL_FOLDER.exists(),
            "words_model": (words / "mots.npz").exists(),
            "avatar": (words / "avatar.json").exists(),
            "letters": (words / "lettres.json").exists(),
            "letter_model": (words / "lettres_svm.pkl").exists()}


@app.websocket("/stt")
async def speech_to_text(socket: WebSocket):
    await socket.accept()
    try:
        recognizer = await run_in_threadpool(new_recognizer)
    except Exception as error:  # noqa: BLE001 - sent to the extension
        await socket.close(1011, str(error)[:120])
        return
    print("Listening to a Meet tab.")
    last_partial = ""
    try:
        while True:
            chunk = await socket.receive_bytes()
            finished = await run_in_threadpool(recognizer.AcceptWaveform, chunk)
            if finished:
                text = json.loads(recognizer.Result()).get("text", "").strip()
                last_partial = ""
                if text and not is_noise(text):
                    print(f"  heard: {text}")
                    await socket.send_json({"text": text})
            else:
                partial = json.loads(recognizer.PartialResult()).get("partial", "").strip()
                if is_noise(partial):
                    partial = ""
                if partial != last_partial:
                    last_partial = partial
                    await socket.send_json({"partial": partial})
    except (WebSocketDisconnect, RuntimeError):
        pass
    print("Stopped listening.")
