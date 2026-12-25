// SpeakAble panel, inside the Google Meet page, for the Deaf person only.
//  - My signs -> participants: letters (camera photos recognised by Salma's
//    model, inside the extension) build my message, written in my video by
//    camera.js. Word signs ("Sign a word") need the advanced local server.
//  - Participants -> me: their speech arrives as text from the Google Meet
//    captions (captions.js), or from the local server in the advanced mode. It
//    is shown in large letters and signed by the 3D hands (avatar.js).
(() => {
  if (window.__speakablePanel) return;
  window.__speakablePanel = true;

  const FROM_PANEL = 'speakable-panel';
  const FROM_CAMERA = 'speakable-camera';
  const LETTER_MS = 700;   // time per letter in the ASL speller
  const PHOTO_PAUSE = 120; // pause between two photos in automatic mode
  const STABLE = 3;        // a letter is written when seen this many times in a row

  let host = null;
  let ui = null;
  let code = null;
  let cameraOn = false;
  let auto = false;
  let running = false;
  let message = '';
  let showInVideo = true;
  let lastLetter = null;
  let candidate = null;   // letter seen in the last photos
  let seen = 0;           // how many times in a row
  let nextPhoto = 0;
  const photos = new Map();
  const clips = new Map();
  let spellTimer = 0;
  let mirrorLetters = true;
  let avatar = null;      // SpeakAbleAvatar, or null when WebGL is not available
  let vocabulary = {};    // known word signs (from the local server)
  let lastHeard = '';
  let recordingWord = false;
  let wordsAvailable = false; // word signs: only with the advanced local server
  let listenSource = 'captions';
  let reader = null;          // SpeakAbleCaptions.Reader while listening
  let lastCaptionClick = 0;
  const WORD_MS = 2200;   // length of a word sign clip
  const WORD_FPS = 12;

  // https://meet.google.com/abc-defg-hij -> "abc-defg-hij"
  function meetingCode() {
    const match = location.pathname.match(/^\/([a-z]{3}-[a-z]{4}-[a-z]{3})$/i);
    return match ? match[1].toLowerCase() : null;
  }

  function toCamera(data) {
    window.postMessage({ source: FROM_PANEL, ...data }, '*');
  }

  window.addEventListener('message', (event) => {
    const data = event.data;
    if (event.source !== window || data?.source !== FROM_CAMERA) return;
    if (data.type === 'camera') {
      cameraOn = data.on;
      if (!cameraOn) setAuto(false);
      render();
    } else if (data.type === 'snap') {
      photos.get(data.id)?.(data.bytes);
      photos.delete(data.id);
    } else if (data.type === 'clip') {
      clips.get(data.id)?.(data.frames || []);
      clips.delete(data.id);
    }
  });

  // ---------- My message ----------

  function setMessage(text) {
    message = text.slice(0, 120);
    toCamera({ type: 'text', text: message, show: showInVideo });
    render();
  }

  function takePhoto() {
    return new Promise((resolve) => {
      const id = nextPhoto++;
      photos.set(id, resolve);
      toCamera({ type: 'snap', id, mirror: mirrorLetters });
      setTimeout(() => { if (photos.delete(id)) resolve(null); }, 3000);
    });
  }

  function toBase64(bytes) {
    let text = '';
    const view = new Uint8Array(bytes);
    for (let i = 0; i < view.length; i += 0x8000) {
      text += String.fromCharCode(...view.subarray(i, i + 0x8000));
    }
    return btoa(text);
  }

  async function recognizeOnce() {
    const bytes = await takePhoto();
    if (!bytes) throw new Error('No camera image. Turn on your camera in Meet.');
    const answer = await chrome.runtime.sendMessage({ type: 'predict', image: toBase64(bytes) });
    if (!answer?.ok) throw new Error(answer?.error || 'The sign recognition did not answer.');
    return answer.result;
  }

  // Stabilization: a letter is written only when it is recognised with
  // confidence in STABLE photos in a row, so the hand shapes in between two
  // letters are ignored. A sign that stays in place is written once: for a
  // double letter (LL), lower the hand (or open it), then sign again.
  function useResult(result) {
    const percent = Math.round((result.confidence || 0) * 100);
    if (result.status === 'no_hand') {
      lastLetter = null;
      candidate = null;
      seen = 0;
      setStatus('Show your hand to the camera (whole hand visible, good light).');
      return;
    }
    const letter = result.sign ? String(result.sign).toUpperCase() : null;
    if (result.status !== 'confirmed' || !letter) {
      seen = 0;
      setStatus(letter ? `Not sure (maybe ${letter}, ${percent}%). Hold the sign still.` : 'Not sure. Hold the sign still.');
      return;
    }
    seen = letter === candidate ? seen + 1 : 1;
    candidate = letter;
    if (letter === lastLetter) {
      setStatus(`Written: ${letter}. Change the sign, or lower your hand to repeat it.`);
    } else if (seen >= STABLE) {
      lastLetter = letter;
      setMessage(message + letter);
      setStatus(`Written: ${letter} (${percent}%)`);
    } else {
      setStatus(`Seen: ${letter} (${percent}%). Hold it...`);
    }
  }

  async function setAuto(on) {
    auto = on;
    render();
    if (!on || running) return;
    running = true;
    lastLetter = null;
    candidate = null;
    seen = 0;
    setStatus('Watching your signs...');
    try {
      while (auto) {
        if (!cameraOn) { setStatus('Turn on your camera in Meet.'); break; }
        useResult(await recognizeOnce());
        await new Promise((done) => setTimeout(done, PHOTO_PAUSE));
      }
      if (!auto) setStatus('Stopped. Click "Start signing" to continue.');
    } catch (error) {
      setStatus(error.message, true);
    }
    running = false;
    auto = false;
    render();
  }

  // ---------- Word signs ----------

  function recordClip() {
    return new Promise((resolve) => {
      const id = nextPhoto++;
      clips.set(id, resolve);
      toCamera({ type: 'clip', id, ms: WORD_MS, fps: WORD_FPS });
      setTimeout(() => { if (clips.delete(id)) resolve([]); }, WORD_MS + 4000);
    });
  }

  async function signWord() {
    if (recordingWord || auto) return;
    if (!cameraOn) { setStatus('Turn on your camera in Meet.', true); return; }
    recordingWord = true;
    render();
    try {
      for (const count of ['3', '2', '1']) {
        setStatus(`Get ready: ${count}`);
        await new Promise((done) => setTimeout(done, 700));
      }
      setStatus('Sign your word now...');
      const frames = await recordClip();
      if (frames.length < 4) throw new Error('No camera images. Is your camera on in Meet?');
      setStatus('Recognizing the word...');
      const answer = await chrome.runtime.sendMessage({ type: 'predict-word', frames: frames.map(toBase64) });
      if (!answer?.ok) throw new Error(answer?.error || 'The word recognition did not answer.');
      const result = answer.result;
      if (result.status === 'confirmed') {
        const word = String(result.text || result.sign).toUpperCase();
        const before = message && !message.endsWith(' ') ? `${message} ` : message;
        setMessage(`${before}${word} `);
        lastLetter = null;
        setStatus(`Seen: ${word} (${Math.round((result.confidence || 0) * 100)}%)`);
      } else if (result.status === 'no_hand') {
        setStatus('No hand seen. Sign in front of the camera, then try again.', true);
      } else {
        const guess = result.text ? ` (maybe ${String(result.text).toUpperCase()})` : '';
        setStatus(`Not sure${guess}. Try again, a bit slower.`, true);
      }
    } catch (error) {
      setStatus(error.message, true);
    }
    recordingWord = false;
    render();
  }

  // ---------- Participants -> me ----------

  let finals = [];
  function onSpeech(data) {
    const gloss = globalThis.SpeakAbleGloss;
    if (data.text) {
      ui.partial.textContent = '';
      if (gloss?.isNoise(data.text)) return; // "huh", "uh": only noise
      finals = [...finals, data.speaker ? `${data.speaker}: ${data.text}` : data.text].slice(-3);
      showInSigns(data.text);
    } else if (data.partial !== undefined) {
      ui.partial.textContent = gloss?.isNoise(data.partial) ? '' : data.partial;
    }
    ui.heard.replaceChildren(...finals.map((line) => {
      const p = document.createElement('p');
      p.textContent = line;
      return p;
    }));
  }

  // The avatar signs the sentence; without avatar data, hand images spell it.
  function showInSigns(text, replay = false) {
    if (!replay) lastHeard = text;
    const letters = avatar?.hasLetters() ? avatar.data.letters : null;
    const plan = globalThis.SpeakAbleGloss?.plan(text, vocabulary, letters) || [];
    if (avatar && plan.length && (replay ? avatar.replay(plan) : avatar.play(plan))) {
      ui.speller.hidden = true;
      return;
    }
    ui.speller.hidden = false;
    spell(plan.map((item) => item.label).join(' ') || text);
  }

  function setupAvatar(container) {
    try {
      avatar = new globalThis.SpeakAbleAvatar(container);
      avatar.onLabel = (label, letter) => {
        ui.signLetter.textContent = letter || '';
        ui.signLabel.textContent = label ? label.split(' · ')[0] : '';
      };
    } catch (error) {
      console.warn('[SpeakAble] 3D avatar not available, hand images used instead.', error);
      avatar = null;
      container.hidden = true;
    }
    loadAvatarData();
  }

  async function loadAvatarData() {
    const answer = await chrome.runtime.sendMessage({ type: 'get-avatar' }).catch(() => null);
    if (!ui) return;
    vocabulary = answer?.vocabulary || {};
    wordsAvailable = Boolean(answer?.words);
    if (avatar && answer?.avatar) avatar.setData(answer.avatar);
    const words = avatar?.hasWords() ? Object.keys(avatar.data.words).length : 0;
    if (!avatar) {
      ui.avatarNote.textContent = 'ASL hand pictures are used (3D is not available in this browser).';
    } else {
      ui.avatarNote.textContent = words
        ? `The hands sign ${words} words and fingerspell the others.`
        : 'The hands fingerspell each word (ASL alphabet).';
    }
    render();
  }

  async function loadLetters() {
    const answer = await chrome.runtime.sendMessage({ type: 'letters-info' }).catch(() => null);
    if (!ui) return;
    if (answer?.ok && answer.letters) {
      ui.lettersNote.textContent = `Letters known by the model: ${answer.letters.join(' ')}.`;
    } else if (answer?.ok) {
      ui.lettersNote.textContent = 'Letters: online API.';
    } else {
      ui.lettersNote.textContent = answer?.error || '';
    }
  }

  // ---------- Listening: Google Meet captions ----------

  function setListenState(text, kind = '') {
    if (!ui) return;
    ui.listenState.textContent = text;
    ui.listenState.classList.toggle('on', kind === 'on');
    ui.listenState.classList.toggle('error', kind === 'error');
  }

  function startCaptions() {
    const captions = globalThis.SpeakAbleCaptions;
    reader?.stop();
    lastCaptionClick = Date.now();
    captions.turnOn();
    reader = new captions.Reader({
      onPartial: (text) => { if (ui) ui.partial.textContent = text; },
      onFinal: (data) => onSpeech(data),
      onState: (state) => {
        if (state === 'on') {
          setListenState('Listening: Google Meet captions are on.', 'on');
        } else if (state === 'waiting') {
          setListenState('Listening: Meet captions are on. Waiting for someone to speak (in English).', 'on');
        } else if (state === 'off') {
          // Captions still off: try again, at most every 8 seconds. Never
          // click when Meet says they are on (that would turn them off).
          if (Date.now() - lastCaptionClick > 8000) {
            lastCaptionClick = Date.now();
            captions.turnOn();
          }
          setListenState('Turning on the Meet captions... If they stay off, press C on the keyboard or click "CC" at the bottom of Meet.', 'error');
        } else {
          setListenState('Meet captions not found yet. Click "CC" (Turn on captions) at the bottom of Meet.', 'error');
        }
      },
    });
    reader.start();
    render();
  }

  function stopCaptions() {
    reader?.stop();
    reader = null;
    if (ui) ui.partial.textContent = '';
    setListenState('Not listening. Click "Start listening".');
    render();
  }

  function toggleListening() {
    if (listenSource === 'server') {
      setListenState('Advanced mode: click the SpeakAble icon in the Chrome toolbar.', 'error');
      return;
    }
    if (reader) stopCaptions();
    else startCaptions();
  }

  // Fingerspelling: one ASL hand image per letter, a short pause between words.
  function spell(text) {
    clearTimeout(spellTimer);
    const letters = [];
    for (const word of text.toUpperCase().normalize('NFD').split(/\s+/)) {
      const clean = word.replace(/[^A-Z]/g, '');
      if (!clean) continue;
      for (const letter of clean) letters.push({ letter, word: clean });
      letters.push(null); // pause between words
    }
    let index = 0;
    const step = () => {
      const item = letters[index++];
      if (item === undefined) { ui.hand.hidden = true; ui.spelledWord.textContent = ''; return; }
      if (item) {
        ui.hand.hidden = false;
        ui.hand.src = chrome.runtime.getURL(`asl/${item.letter.toLowerCase()}.png`);
        ui.hand.alt = item.letter;
        ui.letter.textContent = item.letter;
        ui.spelledWord.textContent = item.word;
      } else {
        ui.letter.textContent = '';
      }
      spellTimer = setTimeout(step, item ? LETTER_MS : LETTER_MS / 2);
    };
    step();
  }

  chrome.runtime.onMessage.addListener((data) => {
    if (!ui) return;
    if (data.type === 'speech') onSpeech(data);
    if (data.type === 'toggle-listening') toggleListening();
    if (data.type === 'listening' && listenSource === 'server') {
      if (data.on) loadAvatarData();
      ui.listenState.textContent = data.on
        ? 'Listening to the participants.'
        : (data.error || 'Not listening. Click the SpeakAble icon in the Chrome toolbar to start.');
      ui.listenState.classList.toggle('on', Boolean(data.on));
      ui.listenState.classList.toggle('error', Boolean(data.error));
    }
  });

  // ---------- Interface ----------

  function setStatus(text, error = false) {
    if (!ui) return;
    ui.status.textContent = text;
    ui.status.classList.toggle('error', error);
  }

  function render() {
    if (!ui) return;
    ui.message.textContent = message || '...';
    ui.auto.textContent = auto ? 'Stop signing' : 'Start signing';
    ui.auto.classList.toggle('active', auto);
    ui.auto.disabled = (!cameraOn && !auto) || recordingWord;
    ui.word.disabled = !cameraOn || auto || recordingWord;
    ui.word.hidden = !wordsAvailable;
    ui.auto.parentElement.classList.toggle('single', !wordsAvailable);
    ui.listen.hidden = listenSource === 'server';
    ui.listen.textContent = reader ? 'Stop listening' : 'Start listening';
    ui.listen.classList.toggle('active', Boolean(reader));
    ui.word.textContent = recordingWord ? 'Recording...' : 'Sign a word';
    ui.camera.textContent = cameraOn ? 'Camera on' : 'Camera off in Meet';
    ui.camera.classList.toggle('error', !cameraOn);
    ui.show.checked = showInVideo;
  }

  const STYLE = `
    :host { all: initial; }
    * { box-sizing: border-box; font-family: Arial, sans-serif; }
    [hidden] { display: none !important; }
    .panel { position: fixed; z-index: 2147483646; top: 12px; right: 12px; width: 340px;
      max-height: calc(100vh - 110px); overflow-y: auto; background: #f8fafc; color: #111827;
      border-radius: 16px; box-shadow: 0 8px 30px rgb(0 0 0 / .45); padding: 12px; }
    .panel.small .body { display: none; }
    header { display: flex; align-items: center; justify-content: space-between; gap: 8px; }
    h1 { font-size: 18px; margin: 0; color: #0b3d91; }
    h2 { font-size: 14px; margin: 14px 0 6px; text-transform: uppercase; letter-spacing: .04em; color: #374151; }
    button { font-size: 15px; font-weight: 700; border-radius: 10px; border: 2px solid #0b3d91;
      background: #fff; color: #0b3d91; padding: 8px 10px; cursor: pointer; }
    button.main { background: #0b3d91; color: #fff; width: 100%; padding: 12px; font-size: 17px; }
    button.main.active { background: #b91c1c; border-color: #b91c1c; }
    button:disabled { opacity: .5; cursor: default; }
    button:focus-visible { outline: 3px solid #f59e0b; }
    .row { display: flex; gap: 6px; margin-top: 8px; }
    .row button { flex: 1; padding: 8px 4px; }
    .message { font-size: 26px; font-weight: 800; letter-spacing: .05em; min-height: 40px;
      background: #fff; border: 1px solid #cbd5e1; border-radius: 10px; padding: 8px; overflow-wrap: anywhere; }
    .status { font-size: 14px; margin: 6px 0 0; color: #1f2937; min-height: 18px; }
    .error { color: #b91c1c !important; }
    .on { color: #166534; }
    .camera { font-size: 13px; font-weight: 700; color: #166534; }
    label { display: flex; align-items: center; gap: 6px; font-size: 14px; margin-top: 8px; }
    .heard p { font-size: 20px; font-weight: 700; margin: 4px 0; }
    .heard p:last-child { font-size: 24px; color: #0b3d91; }
    .partial { font-size: 16px; color: #6b7280; min-height: 20px; margin: 2px 0; }
    .speller { display: flex; align-items: center; gap: 12px; margin-top: 8px; min-height: 120px;
      background: #fff; border: 1px solid #cbd5e1; border-radius: 10px; padding: 8px; }
    .speller img { width: 110px; height: 110px; object-fit: contain; }
    .speller .letter { font-size: 44px; font-weight: 800; color: #0b3d91; }
    .speller .word { font-size: 15px; color: #374151; }
    .note { font-size: 12px; color: #4b5563; }
    .avatar { width: 100%; height: 230px; margin-top: 8px; border-radius: 12px;
      background: linear-gradient(#e8eef8, #f8fafc); border: 1px solid #cbd5e1; overflow: hidden; }
    .avatar canvas { width: 100%; height: 100%; display: block; }
    .signLabel { font-size: 20px; font-weight: 800; color: #0b3d91; text-align: center; min-height: 26px; margin: 4px 0 0; }
    .modes { display: grid; grid-template-columns: 1fr 1fr; gap: 6px; margin-top: 8px; }
    .modes button { padding: 12px 6px; }
    .modes.single { grid-template-columns: 1fr; }
    .signLetter { font-size: 40px; font-weight: 800; color: #0b3d91; text-align: center; min-height: 46px; margin: 0; }
    .signLabel { font-size: 16px; }`;

  function element(tag, props = {}, ...children) {
    const node = document.createElement(tag);
    Object.assign(node, props);
    node.append(...children);
    return node;
  }

  function mount() {
    host = element('div', { id: 'speakable-ai' });
    const root = host.attachShadow({ mode: 'closed' });
    ui = {};
    ui.camera = element('span', { className: 'camera' });
    ui.message = element('div', { className: 'message', role: 'status' });
    ui.status = element('p', { className: 'status', role: 'status' });
    ui.auto = element('button', { className: 'main', onclick: () => setAuto(!auto) });
    ui.show = element('input', { type: 'checkbox', checked: true, onchange: () => {
      showInVideo = ui.show.checked;
      setMessage(message);
    } });
    ui.listenState = element('p', { className: 'status', textContent: 'Not listening. Click "Start listening".' });
    ui.listen = element('button', { className: 'main', onclick: () => toggleListening() });
    ui.lettersNote = element('p', { className: 'note' });
    ui.signLetter = element('p', { className: 'signLetter', ariaLive: 'polite' });
    ui.heard = element('div', { className: 'heard', ariaLive: 'polite' });
    ui.partial = element('p', { className: 'partial' });
    ui.hand = element('img', { hidden: true });
    ui.letter = element('div', { className: 'letter' });
    ui.spelledWord = element('div', { className: 'word' });
    ui.word = element('button', { className: 'main', onclick: () => signWord() });
    ui.avatarBox = element('div', { className: 'avatar' });
    ui.signLabel = element('p', { className: 'signLabel', ariaLive: 'polite' });
    ui.avatarNote = element('p', { className: 'note', textContent: 'Loading the avatar...' });
    const toggle = element('button', { textContent: 'Hide', onclick: () => {
      panel.classList.toggle('small');
      toggle.textContent = panel.classList.contains('small') ? 'Show' : 'Hide';
    } });

    const panel = element('section', { className: 'panel' },
      element('header', {}, element('h1', { textContent: 'SpeakAble AI' }), toggle),
      element('div', { className: 'body' },
        element('h2', { textContent: 'My signs → participants' }),
        ui.camera,
        ui.message,
        ui.status,
        element('div', { className: 'modes' }, ui.auto, ui.word),
        element('p', { className: 'note', textContent:
          '"Start signing": sign one letter at a time and hold it still. Lower your hand between two identical letters.' }),
        ui.lettersNote,
        element('div', { className: 'row' },
          element('button', { textContent: 'Space', onclick: () => {
            if (message && !message.endsWith(' ')) setMessage(`${message} `);
            lastLetter = null;
          } }),
          element('button', { textContent: 'Delete', onclick: () => {
            setMessage(message.slice(0, -1));
            lastLetter = null;
          } }),
          element('button', { textContent: 'Clear', onclick: () => {
            setMessage('');
            lastLetter = null;
          } })),
        element('label', {}, ui.show, 'Show my message in my Meet video'),
        element('p', { className: 'note', textContent:
          'In your own preview Meet shows a mirror image, so the text looks reversed. The others see it normally.' }),
        element('h2', { textContent: 'Participants → me' }),
        ui.listen,
        ui.listenState,
        ui.heard,
        ui.partial,
        ui.avatarBox,
        ui.signLetter,
        ui.signLabel,
        (ui.speller = element('div', { className: 'speller', hidden: true }, ui.hand,
          element('div', {}, ui.letter, ui.spelledWord))),
        ui.avatarNote,
        element('div', { className: 'row' },
          element('button', { textContent: 'Replay in ASL', onclick: () => {
            if (lastHeard) showInSigns(lastHeard, true);
          } })),
      ));
    root.append(element('style', { textContent: STYLE }), panel);
    document.documentElement.append(host);
    setupAvatar(ui.avatarBox);
    chrome.runtime.sendMessage({ type: 'get-settings' }).then((values) => {
      if (!values) return;
      mirrorLetters = values.mirrorLetters !== false;
      listenSource = values.listenSource || 'captions';
      if (listenSource === 'server') {
        setListenState('Advanced mode: click the SpeakAble icon in the Chrome toolbar to listen.');
      }
      render();
    }).catch(() => {});
    loadLetters();
    toCamera({ type: 'hello' });
    setMessage('');
    chrome.runtime.sendMessage({ type: 'panel-ready' }).catch(() => {});
  }

  function unmount() {
    auto = false;
    reader?.stop();
    reader = null;
    clearTimeout(spellTimer);
    avatar?.dispose();
    avatar = null;
    host?.remove();
    host = null;
    ui = null;
    finals = [];
  }

  // Meet changes page without reloading: the address is checked regularly.
  function check() {
    const now = meetingCode();
    if (now === code) return;
    unmount();
    code = now;
    if (code) mount();
  }
  check();
  setInterval(check, 1000);
})();
