// Offscreen page: letter recognition inside the extension, without a server.
// MediaPipe finds the 21 points of the hand in the photo, then Salma's model
// (lettres.js + models/lettres_svm.json) gives the letter and its confidence.
// Same answers as Salma's API: {sign, confidence, status}.
import { FilesetResolver, HandLandmarker } from './vendor/mediapipe/vision_bundle.mjs';

let ready = null;

function load() {
  ready ??= (async () => {
    const files = await FilesetResolver.forVisionTasks(chrome.runtime.getURL('vendor/mediapipe/wasm'));
    const detector = await HandLandmarker.createFromOptions(files, {
      baseOptions: { modelAssetPath: chrome.runtime.getURL('models/hand_landmarker.task'), delegate: 'CPU' },
      runningMode: 'IMAGE',
      numHands: 1,
      // Same settings as Salma's HandDetector.
      minHandDetectionConfidence: 0.1,
      minHandPresenceConfidence: 0.1,
    });
    const data = await fetch(chrome.runtime.getURL('models/lettres_svm.json')).then((r) => r.json());
    return { detector, model: new globalThis.SpeakAbleLetters.LetterModel(data), letters: data.classes };
  })();
  ready.catch(() => { ready = null; });
  return ready;
}

async function recognize(base64) {
  const { detector, model } = await load();
  const bytes = Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
  const image = await createImageBitmap(new Blob([bytes], { type: 'image/jpeg' }));
  const canvas = new OffscreenCanvas(image.width, image.height);
  canvas.getContext('2d').drawImage(image, 0, 0);
  image.close();
  const result = detector.detect(canvas);
  if (!result.landmarks?.length) return { sign: null, confidence: null, status: 'no_hand' };
  const points = result.landmarks[0].map((p) => [p.x, p.y, p.z]);
  const hand = result.handedness?.[0]?.[0];
  const handedness = hand?.categoryName;
  const letters = globalThis.SpeakAbleLetters;
  let best = model.predict(letters.preprocess(points, handedness));
  // MediaPipe sometimes gets left and right wrong. When the model is not sure
  // and MediaPipe was not sure either, also try the other hand.
  if (best.status !== 'confirmed' && (hand?.score ?? 0) < 0.9) {
    const other = model.predict(letters.preprocess(points, handedness === 'Left' ? 'Right' : 'Left'));
    if (other.confidence > best.confidence) best = other;
  }
  const { sign, confidence, status } = best;
  return { sign, confidence, status, landmarks: points, handedness };
}

chrome.runtime.onMessage.addListener((data, sender, reply) => {
  if (data.target !== 'recognizer') return;
  if (data.type === 'recognize') {
    recognize(data.image)
      .then((result) => reply({ ok: true, result }))
      .catch((error) => reply({ ok: false, error: `Letter recognition failed: ${error.message}` }));
    return true;
  }
  if (data.type === 'info') {
    load().then(({ letters }) => reply({ ok: true, letters }))
      .catch((error) => reply({ ok: false, error: error.message }));
    return true;
  }
});
