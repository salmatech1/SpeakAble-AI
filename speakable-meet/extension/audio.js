// Offscreen page: receives the sound of the Meet tab, keeps it audible, and
// streams it to the speech to text server (16 kHz, 16-bit mono PCM).
// The server answers with {"partial": "..."} while someone speaks and
// {"text": "..."} at the end of a sentence.
let stream = null;
let playback = null;
let processing = null;
let socket = null;

function stop() {
  stream?.getTracks().forEach((track) => track.stop());
  stream = null;
  playback?.close();
  playback = null;
  processing?.close();
  processing = null;
  const old = socket;
  socket = null;
  old?.close();
}

async function start(streamId, sttUrl) {
  stop();
  socket = new WebSocket(sttUrl);
  socket.binaryType = 'arraybuffer';
  await new Promise((done, fail) => {
    socket.onopen = done;
    socket.onerror = () => fail(new Error(
      'The speech to text server cannot be reached. Start it with lancer-serveur.bat.'));
  });
  const current = socket;
  socket.onmessage = (event) => {
    try {
      chrome.runtime.sendMessage({ type: 'speech-result', result: JSON.parse(event.data) });
    } catch { /* ignore */ }
  };
  socket.onclose = () => {
    if (socket === current) {
      chrome.runtime.sendMessage({ type: 'audio-error', error: 'The speech to text server stopped.' });
      stop();
    }
  };

  stream = await navigator.mediaDevices.getUserMedia({
    audio: { mandatory: { chromeMediaSource: 'tab', chromeMediaSourceId: streamId } },
    video: false,
  });
  // Capturing a tab mutes it: play the sound again so the meeting stays audible.
  playback = new AudioContext();
  playback.createMediaStreamSource(stream).connect(playback.destination);

  // A 16 kHz context: Chrome converts the sound to the rate the server needs.
  processing = new AudioContext({ sampleRate: 16000 });
  const source = processing.createMediaStreamSource(stream);
  const node = processing.createScriptProcessor(4096, 1, 1);
  node.onaudioprocess = (event) => {
    if (socket?.readyState !== WebSocket.OPEN) return;
    const input = event.inputBuffer.getChannelData(0);
    const pcm = new Int16Array(input.length);
    for (let i = 0; i < input.length; i++) {
      const value = Math.max(-1, Math.min(1, input[i]));
      pcm[i] = value < 0 ? value * 0x8000 : value * 0x7fff;
    }
    socket.send(pcm.buffer);
  };
  source.connect(node);
  // The node must be connected to run; a zero gain keeps it silent.
  const silent = processing.createGain();
  silent.gain.value = 0;
  node.connect(silent).connect(processing.destination);
}

chrome.runtime.onMessage.addListener((data, sender, reply) => {
  if (data.target !== 'audio') return;
  if (data.type === 'start') {
    start(data.streamId, data.sttUrl)
      .then(() => reply({ ok: true }))
      .catch((error) => { stop(); reply({ ok: false, error: error.message }); });
    return true;
  }
  if (data.type === 'stop') stop();
});
