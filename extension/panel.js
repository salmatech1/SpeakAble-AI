// Text link with the other person, through signaling/signaling.py (/companion).
// This panel does not read the Meet page, its videos or its captions.
const $ = (id) => document.getElementById(id);
const DEFAULT_SERVER = 'ws://127.0.0.1:8000';
const clientId = crypto.randomUUID();

let socket = null;
let session = null; // { url, code, role }
let retry = 0;
let attempt = 0;
let nextId = 0;
const pending = new Map(); // message id -> <small> showing its state

function newCode() {
  // Without 0/O and 1/I, which are easy to confuse.
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  return [...crypto.getRandomValues(new Uint8Array(6))].map((n) => chars[n % 32]).join('');
}

function setStatus(text, ok = false) {
  $('status').textContent = session ? `${session.code} · ${text}` : text;
  $('status').classList.toggle('ok', ok);
}

function setPeer(online) {
  setStatus(online ? 'The other person is here.' : 'Waiting for the other person...', online);
}

function addMessage(text, mine) {
  const item = document.createElement('li');
  item.textContent = text;
  const state = document.createElement('small');
  state.textContent = mine ? 'Me · sending...' : 'Other person';
  item.append(state);
  item.classList.toggle('mine', mine);
  $('messages').prepend(item);
  return state;
}

function show(inSession) {
  $('join').hidden = inSession;
  $('session').hidden = !inSession;
}

function join(role) {
  const code = $('code').value.trim().toUpperCase();
  const server = $('server').value.trim().replace(/^http/i, 'ws').replace(/\/+$/, '');
  $('error').textContent = '';
  if (!/^[A-Z0-9]{4,12}$/.test(code)) {
    $('error').textContent = 'The code must have 4 to 12 letters or numbers.';
    return;
  }
  let url;
  try {
    url = new URL(`${server}/companion/${code}`);
    if (!/^wss?:$/.test(url.protocol)) throw new Error();
  } catch {
    $('error').textContent = 'Invalid server address.';
    return;
  }
  url.search = new URLSearchParams({ role, id: clientId });
  chrome.storage.local.set({ server: $('server').value.trim(), code });

  session = { url, code, role };
  attempt = 0;
  $('messages').replaceChildren();
  $('last').textContent = '';
  $('readRow').hidden = role === 'deaf';
  $('hint').hidden = role !== 'deaf';
  show(true);
  connect();
}

function connect() {
  setStatus(attempt ? 'Reconnecting...' : 'Connecting...');
  const current = new WebSocket(session.url);
  socket = current;
  current.onmessage = (event) => {
    if (current === socket) onData(JSON.parse(event.data));
  };
  current.onclose = (event) => {
    if (current === socket) onClosed(event.code);
  };
}

function onData(data) {
  if (data.type === 'joined') {
    attempt = 0;
    $('error').textContent = '';
    setPeer(data.peer);
  } else if (data.type === 'peer') {
    setPeer(data.online);
  } else if (data.type === 'message') {
    addMessage(data.text, false);
    $('last').textContent = data.text;
    if (session.role === 'hearing' && $('read').checked) {
      const voice = new SpeechSynthesisUtterance(data.text.toLowerCase());
      voice.lang = 'en-US';
      speechSynthesis.speak(voice);
    }
  } else if (data.type === 'sent') {
    const state = pending.get(data.id);
    if (state) state.textContent = data.delivered ? 'Me · delivered' : 'Me · NOT delivered';
    pending.delete(data.id);
  }
}

function onClosed(code) {
  socket = null;
  for (const state of pending.values()) state.textContent = 'Me · NOT delivered';
  pending.clear();
  if (code >= 4400 && code < 4500) { // Refused: trying again would not help.
    leave();
    $('error').textContent = code === 4409
      ? 'Someone already has this role in this session. Choose the other role or another code.'
      : 'The server refused this session.';
    return;
  }
  attempt += 1;
  setStatus('Reconnecting...');
  $('error').textContent = 'Cannot reach the server. Trying again...';
  retry = setTimeout(connect, Math.min(attempt, 8) * 1000);
}

function leave() {
  clearTimeout(retry);
  const old = socket;
  socket = null;
  session = null;
  pending.clear();
  old?.close();
  speechSynthesis.cancel();
  $('error').textContent = '';
  show(false);
}

function send(event) {
  event?.preventDefault();
  const text = $('text').value.trim();
  if (!text) return;
  if (socket?.readyState !== WebSocket.OPEN) {
    $('error').textContent = 'Not connected yet. Your message is kept, try again soon.';
    return;
  }
  const id = nextId++;
  pending.set(id, addMessage(text, true));
  socket.send(JSON.stringify({ id, text }));
  $('text').value = '';
}

$('new').onclick = () => { $('code').value = newCode(); };
$('join').onsubmit = (event) => event.preventDefault();
for (const button of document.querySelectorAll('.role')) {
  button.onclick = () => join(button.dataset.role);
}
$('compose').onsubmit = send;
$('text').onkeydown = (event) => {
  if (event.key === 'Enter' && !event.shiftKey && !event.isComposing) send(event);
};
$('read').onchange = () => { if (!$('read').checked) speechSynthesis.cancel(); };
$('leave').onclick = leave;

chrome.storage.local.get(['server', 'code']).then((saved) => {
  $('server').value = saved.server || DEFAULT_SERVER;
  $('code').value = saved.code || '';
});
