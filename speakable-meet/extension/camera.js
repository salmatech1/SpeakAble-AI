// Runs inside the Google Meet page (world MAIN), before Meet starts.
// When Meet asks for the camera, Meet receives a copy of the video with the
// Deaf person's message written at the bottom. Every participant sees it,
// without installing anything. The same video frames are used to recognize
// the signs (photos asked by panel.js), so the camera is opened only once.
(() => {
  if (window.__speakableCamera) return;
  window.__speakableCamera = true;

  const FROM_PANEL = 'speakable-panel';
  const TO_PANEL = 'speakable-camera';
  const SNAP_WIDTH = 640;

  let text = '';
  let show = true;
  let live = 0; // number of camera copies currently running
  const waiting = []; // photos asked by the panel: {id, mirror}
  let clip = null; // short recording for word signs: {id, until, every, next, parts}

  function tell(data, transfer) {
    window.postMessage({ source: TO_PANEL, ...data }, '*', transfer);
  }

  window.addEventListener('message', (event) => {
    const data = event.data;
    if (event.source !== window || data?.source !== FROM_PANEL) return;
    if (data.type === 'text') {
      text = String(data.text ?? '').slice(0, 120);
      show = data.show !== false;
    } else if (data.type === 'snap') {
      if (live) waiting.push({ id: data.id, mirror: data.mirror !== false });
      else tell({ type: 'snap', id: data.id, bytes: null });
    } else if (data.type === 'clip') {
      if (!live || clip) {
        tell({ type: 'clip', id: data.id, frames: [] });
      } else {
        const now = performance.now();
        clip = { id: data.id, until: now + data.ms, every: 1000 / data.fps, next: now, parts: [] };
      }
    } else if (data.type === 'hello') {
      tell({ type: 'camera', on: live > 0 });
    }
  });

  // Up to two lines, as large as possible, on a dark band at the bottom.
  function drawText(context, width, height) {
    if (!show || !text) return;
    let size = Math.max(18, Math.round(height / 9));
    const lines = [];
    for (;;) {
      context.font = `bold ${size}px Arial, sans-serif`;
      lines.length = 0;
      let line = '';
      for (const word of text.split(' ')) {
        const next = line ? `${line} ${word}` : word;
        if (context.measureText(next).width <= width * 0.92 || !line) line = next;
        else { lines.push(line); line = word; }
      }
      lines.push(line);
      if (lines.length <= 2 || size <= 18) break;
      size = Math.round(size * 0.85);
    }
    const shown = lines.slice(-2);
    const lineHeight = size * 1.25;
    const band = lineHeight * shown.length + size * 0.5;
    context.fillStyle = 'rgba(0, 0, 0, 0.72)';
    context.fillRect(0, height - band, width, band);
    context.fillStyle = '#ffffff';
    context.textAlign = 'center';
    context.textBaseline = 'middle';
    shown.forEach((value, index) => {
      const y = height - band + size * 0.25 + lineHeight * (index + 0.5);
      context.fillText(value, width / 2, y, width * 0.96);
    });
  }

  // A JPEG of one frame. "mirror" flips it like a selfie, as the photos of the
  // Flutter app the letter model was tested with (without it, L was read as B).
  async function jpeg(frame, maxWidth, mirror) {
    const width = Math.min(maxWidth, frame.displayWidth);
    const height = Math.round(frame.displayHeight * (width / frame.displayWidth));
    const canvas = new OffscreenCanvas(width, height);
    const context = canvas.getContext('2d');
    if (mirror) {
      context.translate(width, 0);
      context.scale(-1, 1);
    }
    context.drawImage(frame, 0, 0, width, height);
    frame.close();
    const blob = await canvas.convertToBlob({ type: 'image/jpeg', quality: 0.9 });
    return blob.arrayBuffer();
  }

  async function sendSnaps(frame, asked) {
    for (const mirror of [true, false]) {
      const group = asked.filter((item) => item.mirror === mirror);
      if (!group.length) continue;
      const bytes = await jpeg(frame.clone(), SNAP_WIDTH, mirror);
      group.forEach((item) => tell({ type: 'snap', id: item.id, bytes: bytes.slice(0) }));
    }
    frame.close();
  }

  // Word signs: about 2 seconds of small images, sent together at the end.
  function recordClip(frame, now) {
    if (now >= clip.until) {
      const done = clip;
      clip = null;
      Promise.all(done.parts).then((frames) => {
        const kept = frames.filter(Boolean);
        tell({ type: 'clip', id: done.id, frames: kept }, kept);
      });
      return;
    }
    if (now >= clip.next) {
      clip.next += clip.every;
      clip.parts.push(jpeg(frame.clone(), 320, false).catch(() => null));
    }
  }

  function withText(track) {
    const processor = new MediaStreamTrackProcessor({ track });
    const generator = new MediaStreamTrackGenerator({ kind: 'video' });
    let canvas = null;
    let context = null;
    let ended = false;
    const finish = () => {
      if (ended) return;
      ended = true;
      live -= 1;
      tell({ type: 'camera', on: live > 0 });
    };
    live += 1;
    tell({ type: 'camera', on: true });

    const transform = new TransformStream({
      transform(frame, controller) {
        const width = frame.displayWidth;
        const height = frame.displayHeight;
        if (waiting.length) sendSnaps(frame.clone(), waiting.splice(0)).catch(() => {});
        if (clip) recordClip(frame, performance.now());
        if (!canvas || canvas.width !== width || canvas.height !== height) {
          canvas = new OffscreenCanvas(width, height);
          context = canvas.getContext('2d');
        }
        context.drawImage(frame, 0, 0, width, height);
        drawText(context, width, height);
        const copy = new VideoFrame(canvas, { timestamp: frame.timestamp });
        frame.close();
        controller.enqueue(copy);
      },
    });
    processor.readable.pipeThrough(transform).pipeTo(generator.writable)
      .catch(() => {}).finally(finish);

    // When Meet stops the copy, the real camera stops too, and the reverse.
    const stopCopy = generator.stop.bind(generator);
    generator.stop = () => { stopCopy(); track.stop(); finish(); };
    track.addEventListener('ended', () => { stopCopy(); finish(); });
    // Meet sometimes changes the camera settings: pass them to the real camera.
    generator.applyConstraints = (constraints) => track.applyConstraints(constraints);
    generator.getSettings = () => track.getSettings();
    generator.getCapabilities = () => track.getCapabilities();
    generator.getConstraints = () => track.getConstraints();
    Object.defineProperty(generator, 'label', { get: () => track.label });
    return generator;
  }

  const original = MediaDevices.prototype.getUserMedia;
  MediaDevices.prototype.getUserMedia = async function (constraints) {
    const stream = await original.call(this, constraints);
    const video = stream.getVideoTracks();
    if (!video.length || typeof MediaStreamTrackProcessor === 'undefined') return stream;
    try {
      const copy = new MediaStream([...stream.getAudioTracks(), ...video.map(withText)]);
      console.info('[SpeakAble] Camera ready: the message is written in the video.');
      return copy;
    } catch (error) {
      console.warn('[SpeakAble] Could not use the camera copy, normal video kept.', error);
      return stream;
    }
  };
})();
