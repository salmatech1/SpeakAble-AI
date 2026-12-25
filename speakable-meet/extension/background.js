// SpeakAble background service.
//  - Letters: the camera photos go to Salma's model, run inside the extension
//    in an offscreen page (recognizer.js), or to her online API if chosen.
//  - Participants' speech: by default the panel reads the Google Meet captions.
//    Advanced mode (local server): a click on the toolbar icon captures the
//    tab sound in the offscreen page (audio.js) and sends it to the server.
importScripts('defaults.js');

let simulated = 0;

// Chrome may put this service to sleep during a silence: the listening tab is
// kept in session storage so that it is not forgotten.
async function getListeningTab() {
  const { listeningTab } = await chrome.storage.session.get('listeningTab');
  return listeningTab ?? null;
}
function setListeningTab(tabId) {
  return chrome.storage.session.set({ listeningTab: tabId });
}

async function settings() {
  const values = { ...DEFAULTS, ...(await chrome.storage.sync.get(Object.keys(DEFAULTS))) };
  values.localUrl = values.localUrl.replace(/\/+$/, '');
  values.sttUrl = `${values.localUrl.replace(/^http/i, 'ws')}/stt`;
  return values;
}

function isMeeting(url) {
  return /^https:\/\/meet\.google\.com\/[a-z]{3}-[a-z]{4}-[a-z]{3}/i.test(url || '');
}

function tellTab(tabId, data) {
  if (tabId !== null && tabId !== undefined) chrome.tabs.sendMessage(tabId, data).catch(() => {});
}

// ---------- Sign recognition ----------

async function predict(base64) {
  const { letterSource, apiUrl, apiPath, simulation } = await settings();
  if (simulation) {
    const letters = ['C', 'A', null, 'L', null, 'L'];
    const sign = letters[simulated++ % letters.length];
    return sign
      ? { sign, confidence: 0.99, status: 'confirmed' }
      : { sign: null, confidence: 0, status: 'no_hand' };
  }
  if (letterSource !== 'api') {
    await ensureOffscreen();
    const answer = await chrome.runtime.sendMessage({ target: 'recognizer', type: 'recognize', image: base64 });
    if (!answer?.ok) throw new Error(answer?.error || 'The letter recognition did not answer.');
    return answer.result;
  }
  if (!apiUrl) throw new Error('No API address: choose "inside the extension" in the SpeakAble options, or enter the API address.');
  const bytes = Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
  const form = new FormData();
  form.append('file', new Blob([bytes], { type: 'image/jpeg' }), 'sign.jpg');
  let response;
  try {
    response = await fetch(`${apiUrl.replace(/\/+$/, '')}${apiPath.startsWith('/') ? apiPath : `/${apiPath}`}`, {
      method: 'POST',
      body: form,
      headers: { 'ngrok-skip-browser-warning': 'true' },
      signal: AbortSignal.timeout(12000),
    });
  } catch {
    throw new Error('The online letter API cannot be reached (is the Colab running?). Or choose "inside the extension" in the SpeakAble options.');
  }
  if (response.status === 503) throw new Error('The online API has no letter model loaded.');
  if (!response.ok) throw new Error(`Letter recognition answered with error ${response.status}.`);
  const data = await response.json().catch(() => null);
  if (!['confirmed', 'uncertain', 'no_hand'].includes(data?.status)) {
    throw new Error('The sign recognition API sent an unexpected answer.');
  }
  return data;
}

// ---------- Word signs and avatar (local server) ----------

let simulatedWord = 0;

async function predictWord(frames) {
  const { localUrl, simulation } = await settings();
  if (simulation) {
    const words = [['hello', 'Hello'], ['thankyou', 'Thank you'], ['yes', 'Yes']];
    const [sign, text] = words[simulatedWord++ % words.length];
    return { sign, text, confidence: 0.9, status: 'confirmed' };
  }
  const form = new FormData();
  frames.forEach((base64, index) => {
    const bytes = Uint8Array.from(atob(base64), (c) => c.charCodeAt(0));
    form.append('frames', new Blob([bytes], { type: 'image/jpeg' }), `${index}.jpg`);
  });
  let response;
  try {
    response = await fetch(`${localUrl}/mots/predict`, { method: 'POST', body: form, signal: AbortSignal.timeout(30000) });
  } catch {
    throw new Error('The SpeakAble server cannot be reached. Start it with lancer-serveur.bat.');
  }
  if (response.status === 503) throw new Error('The word model is not installed yet (serveur/modeles/mots.npz).');
  if (!response.ok) throw new Error(`The SpeakAble server answered with error ${response.status}.`);
  return response.json();
}

async function loadAvatar() {
  const { localUrl, listenSource } = await settings();
  // Word signs and real hand shapes, when installed in the extension (models/avatar.json).
  const bundled = await fetch(chrome.runtime.getURL('models/avatar.json')).then((r) => r.json()).catch(() => null);
  if (listenSource !== 'server') {
    return { avatar: bundled, vocabulary: bundled?.vocabulary || {}, words: false };
  }
  try {
    const [avatar, vocab] = await Promise.all([
      fetch(`${localUrl}/avatar`, { signal: AbortSignal.timeout(10000) }).then((r) => r.json()),
      fetch(`${localUrl}/mots/vocab`, { signal: AbortSignal.timeout(10000) }).then((r) => r.json()),
    ]);
    return { avatar, vocabulary: vocab.vocabulary || {}, words: true };
  } catch {
    return { avatar: bundled, vocabulary: bundled?.vocabulary || {}, words: false, error: 'The SpeakAble server cannot be reached.' };
  }
}

// ---------- Listening to the participants ----------

let creating = null;
async function ensureOffscreen() {
  const pages = await chrome.runtime.getContexts({ contextTypes: ['OFFSCREEN_DOCUMENT'] });
  if (pages.length) return;
  creating ??= chrome.offscreen.createDocument({
    url: 'offscreen.html',
    reasons: ['WORKERS', 'USER_MEDIA'],
    justification: 'Recognize the ASL letters of the camera photos with the hand model, and capture the Meet tab sound in the advanced mode.',
  }).finally(() => { creating = null; });
  await creating;
}

async function startListening(tab) {
  const { sttUrl } = await settings();
  const streamId = await chrome.tabCapture.getMediaStreamId({ targetTabId: tab.id });
  await ensureOffscreen();
  const answer = await chrome.runtime.sendMessage({ target: 'audio', type: 'start', streamId, sttUrl });
  if (!answer?.ok) throw new Error(answer?.error || 'The sound capture did not start.');
  await setListeningTab(tab.id);
  chrome.action.setBadgeText({ text: 'ON' });
  chrome.action.setBadgeBackgroundColor({ color: '#166534' });
  tellTab(tab.id, { type: 'listening', on: true });
}

async function stopListening(error) {
  chrome.runtime.sendMessage({ target: 'audio', type: 'stop' }).catch(() => {});
  chrome.action.setBadgeText({ text: '' });
  tellTab(await getListeningTab(), { type: 'listening', on: false, error });
  await setListeningTab(null);
}

chrome.action.onClicked.addListener(async (tab) => {
  if (!isMeeting(tab.url)) {
    chrome.runtime.openOptionsPage();
    return;
  }
  const { listenSource } = await settings();
  if (listenSource !== 'server') {
    // Default mode: the panel reads the Meet captions; the icon toggles it.
    tellTab(tab.id, { type: 'toggle-listening' });
    return;
  }
  const listeningTab = await getListeningTab();
  if (listeningTab === tab.id) {
    await stopListening();
    return;
  }
  if (listeningTab !== null) await stopListening();
  try {
    await startListening(tab);
  } catch (error) {
    tellTab(tab.id, { type: 'listening', on: false, error: `Listening failed: ${error.message}` });
  }
});

chrome.tabs.onRemoved.addListener(async (tabId) => {
  if (tabId === await getListeningTab()) stopListening();
});

chrome.runtime.onMessage.addListener((data, sender, reply) => {
  if (data.type === 'predict') {
    predict(data.image)
      .then((result) => reply({ ok: true, result }))
      .catch((error) => reply({ ok: false, error: error.message }));
    return true;
  }
  if (data.type === 'predict-word') {
    predictWord(data.frames)
      .then((result) => reply({ ok: true, result }))
      .catch((error) => reply({ ok: false, error: error.message }));
    return true;
  }
  if (data.type === 'letters-info') {
    settings().then(async ({ letterSource }) => {
      if (letterSource === 'api') return reply({ ok: true, letters: null });
      await ensureOffscreen();
      reply(await chrome.runtime.sendMessage({ target: 'recognizer', type: 'info' }));
    }).catch((error) => reply({ ok: false, error: error.message }));
    return true;
  }
  if (data.type === 'get-avatar') {
    loadAvatar().then(reply);
    return true;
  }
  if (data.type === 'get-settings') {
    settings().then(reply);
    return true;
  }
  if (data.type === 'panel-ready' && sender.tab) {
    getListeningTab().then((tabId) =>
      tellTab(sender.tab.id, { type: 'listening', on: sender.tab.id === tabId }));
  }
  if (data.type === 'speech-result') {
    getListeningTab().then((tabId) => tellTab(tabId, { type: 'speech', ...data.result }));
  }
  if (data.type === 'audio-error') stopListening(data.error);
});

chrome.runtime.onInstalled.addListener((details) => {
  if (details.reason === 'install') chrome.runtime.openOptionsPage();
});
