// SpeakAble signing hands: two realistic 3D hands (three.js, skinned hand
// models from WebXR Input Profiles, MIT licence), no body.
// Fingerspelling uses the alphabet hand shapes (lettres.json from real signers
// when installed, else the built-in alphabet.js). Word signs, when their data
// is installed (avatar.json), replay the hand movements of real signers.
// Coordinates come normalised: shoulders at y = 0 and x = +-0.5, y down. The
// hands face the viewer, so the signer's dominant hand is on the viewer's left.
(() => {
  const LETTER_CENTER = [0, 0.42, 0];      // centre of the fingerspelling hand
  const LETTER_SIZE = 0.85;
  const LETTER_HOLD = 0.6;                 // seconds per letter
  const MOVE = 0.2;                        // seconds from one sign to the next

  // A hand shape (21 points, wrist at 0, palm length 1) placed in the scene.
  function placeShape(shape, wrist, size, mirror) {
    return shape.map((p) => [wrist[0] + (mirror ? -p[0] : p[0]) * size, wrist[1] + p[1] * size, wrist[2] + (p[2] || 0) * size]);
  }

  // MediaPipe points -> joints of the WebXR hand model (25 joints).
  const FINGERS = [[5, 6, 7, 8], [9, 10, 11, 12], [13, 14, 15, 16], [17, 18, 19, 20]];
  const FINGER_NAMES = ['index-finger', 'middle-finger', 'ring-finger', 'pinky-finger'];
  const CHAINS = [
    ['thumb-metacarpal', 'thumb-phalanx-proximal', 'thumb-phalanx-distal', 'thumb-tip'],
    ...FINGER_NAMES.map((f) => [`${f}-metacarpal`, `${f}-phalanx-proximal`, `${f}-phalanx-intermediate`, `${f}-phalanx-distal`, `${f}-tip`]),
  ];

  function jointTargets(P) {
    const lerp = (a, b, t) => a.map((v, k) => v + (b[k] - v) * t);
    const t = { wrist: P[0], 'thumb-metacarpal': P[1], 'thumb-phalanx-proximal': P[2], 'thumb-phalanx-distal': P[3], 'thumb-tip': P[4] };
    FINGERS.forEach(([m, a, b, tip], i) => {
      const f = FINGER_NAMES[i];
      t[`${f}-metacarpal`] = lerp(P[0], P[m], 0.25);
      t[`${f}-phalanx-proximal`] = P[m];
      t[`${f}-phalanx-intermediate`] = P[a];
      t[`${f}-phalanx-distal`] = P[b];
      t[`${f}-tip`] = P[tip];
    });
    return t;
  }

  class Avatar {
    constructor(container) {
      const THREE = globalThis.THREE;
      if (!THREE?.GLTFLoader) throw new Error('three.js is missing');
      this.THREE = THREE;
      this.container = container;
      this.renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true, preserveDrawingBuffer: true });
      this.renderer.setPixelRatio(Math.min(2, globalThis.devicePixelRatio || 1));
      this.renderer.outputColorSpace = THREE.SRGBColorSpace;
      container.append(this.renderer.domElement);
      this.scene = new THREE.Scene();
      this.camera = new THREE.PerspectiveCamera(30, 1, 0.1, 50);
      this.camera.position.set(0, -0.45, 4.2);
      this.camera.lookAt(0, -0.45, 0);
      this.scene.add(new THREE.HemisphereLight(0xfff4ea, 0x8a7d78, 1.5));
      const key = new THREE.DirectionalLight(0xffffff, 2.1);
      key.position.set(1.5, 2, 4);
      const rim = new THREE.DirectionalLight(0xffe2cc, 0.9);
      rim.position.set(-2.5, 1, -2);
      this.scene.add(key, rim);

      this.data = { words: {}, letters: { ...(globalThis.SpeakAbleAlphabet || {}) } };
      this.builtinLetters = true;
      this.queue = [];
      this.hands = [null, null];
      this.current = this.restFrame();
      this.onLabel = () => {};
      this.resize();
      this.ready = this.loadHands().then(() => this.apply(this.current));
    }

    // Two realistic skinned hands (WebXR generic hand, MIT licence).
    async loadHands() {
      const THREE = this.THREE;
      const loader = new THREE.GLTFLoader();
      const skin = new THREE.MeshPhysicalMaterial({
        color: 0xd9a183, roughness: 0.62, metalness: 0, sheen: 0.5, sheenColor: new THREE.Color(0xffc9b0),
        sheenRoughness: 0.6, clearcoat: 0.08, clearcoatRoughness: 0.7,
      });
      const load = async (file) => {
        const buffer = await fetch(chrome.runtime.getURL(`models/hands/${file}`)).then((r) => r.arrayBuffer());
        const gltf = await new Promise((done, fail) => loader.parse(buffer, '', done, fail));
        const root = gltf.scene;
        const bones = {};
        root.traverse((node) => {
          if (node.isBone || node.type === 'Bone' || /wrist|finger|thumb/.test(node.name)) bones[node.name] = node;
          if (node.isSkinnedMesh || node.isMesh) {
            node.material = skin;
            node.frustumCulled = false;
          }
        });
        root.updateMatrixWorld(true);
        const rest = {};
        for (const [name, bone] of Object.entries(bones)) {
          rest[name] = { world: bone.getWorldPosition(new THREE.Vector3()), worldQ: bone.getWorldQuaternion(new THREE.Quaternion()) };
        }
        const palm = rest['middle-finger-phalanx-proximal'].world.distanceTo(rest.wrist.world);
        root.visible = false;
        this.scene.add(root);
        return { root, bones, rest, palm, basis: this.basis(rest, (name) => rest[name].world) };
      };
      // Slot 0: the signer's dominant (right) hand; slot 1: the other hand.
      this.hands = await Promise.all([load('right.glb'), load('left.glb')]);
    }

    // Orientation of the palm: fingers direction, index->pinky, palm normal.
    basis(source, get) {
      const THREE = this.THREE;
      const v = (name) => (get ? get(name) : new THREE.Vector3(...source[name]));
      const wrist = v('wrist');
      const y = v('middle-finger-phalanx-proximal').clone().sub(wrist).normalize();
      const across = v('pinky-finger-phalanx-proximal').clone().sub(v('index-finger-phalanx-proximal'));
      const z = new THREE.Vector3().crossVectors(across, y).normalize();
      const x = new THREE.Vector3().crossVectors(y, z).normalize();
      return new THREE.Matrix4().makeBasis(x, y, z);
    }

    resize() {
      const width = this.container.clientWidth || 300;
      const height = this.container.clientHeight || 260;
      this.renderer.setSize(width, height, false);
      this.camera.aspect = width / height;
      this.camera.updateProjectionMatrix();
    }

    // Hands at rest: both open, a little lower, palms to the viewer.
    restFrame() {
      const open = this.data?.letters?.B || globalThis.SpeakAbleAlphabet?.B;
      if (!open) return { dom: null, sub: null };
      return {
        dom: placeShape(open, [0.42, 1.2, 0], 0.5, false),
        sub: placeShape(open, [-0.42, 1.2, 0], 0.5, true),
      };
    }

    // Poses a hand model: in these models every bone hangs directly from the
    // armature, so each bone is placed at its joint and turned so that it
    // points to the next joint, with the twist of the palm.
    drawHand(hand, points) {
      if (!hand) return;
      hand.root.visible = Boolean(points);
      if (!points) return;
      const THREE = this.THREE;
      const scene = points.map((p) => [-p[0], -p[1], -(p[2] || 0)]);
      const target = jointTargets(scene);
      const T = (name) => new THREE.Vector3(...target[name]);
      const { root, bones, rest } = hand;

      const palm = T('middle-finger-phalanx-proximal').distanceTo(T('wrist'));
      root.position.set(0, 0, 0);
      root.quaternion.identity();
      root.scale.setScalar(palm / hand.palm);
      root.updateMatrixWorld(true);
      const parent = bones.wrist.parent;
      const parentQ = parent.getWorldQuaternion(new THREE.Quaternion()).invert();

      // Palm orientation: from the rest pose of the model to the target.
      const turn = new THREE.Matrix4().multiplyMatrices(this.basis(target), hand.basis.clone().transpose());
      const turnQ = new THREE.Quaternion().setFromRotationMatrix(turn);

      const place = (name, worldQ) => {
        const bone = bones[name];
        if (!bone) return;
        bone.position.copy(parent.worldToLocal(T(name)));
        bone.quaternion.copy(parentQ.clone().multiply(worldQ));
      };
      place('wrist', turnQ.clone().multiply(rest.wrist.worldQ));
      for (const chain of CHAINS) {
        let last = turnQ;
        chain.forEach((name, i) => {
          const next = chain[i + 1];
          if (next && rest[next]) {
            const restDir = rest[next].world.clone().sub(rest[name].world).applyQuaternion(turnQ).normalize();
            const want = T(next).sub(T(name));
            if (want.lengthSq() > 1e-10) last = new THREE.Quaternion().setFromUnitVectors(restDir, want.normalize()).multiply(turnQ);
          }
          place(name, last.clone().multiply(rest[name].worldQ));
        });
      }
      root.updateMatrixWorld(true);
    }

    // One frame: {dom, sub} (only the hands are drawn).
    apply(frame) {
      this.drawHand(this.hands[0], frame.dom);
      this.drawHand(this.hands[1], frame.sub);
      this.renderer.render(this.scene, this.camera);
    }

    setData(data) {
      const real = data?.letters && Object.keys(data.letters).length ? data.letters : null;
      // Real hand shapes (lettres.json) when installed, else the built-in alphabet.
      this.builtinLetters = !real;
      this.data = { words: data?.words || {}, letters: { ...(globalThis.SpeakAbleAlphabet || {}), ...(real || {}) } };
      this.stop();
    }

    hasWords() { return Object.keys(this.data.words).length > 0; }
    hasLetters() { return Object.keys(this.data.letters).length > 0; }

    letterFrame(letter) {
      const shape = this.data.letters[letter];
      if (!shape) return null;
      // The hand is centred in the view, whatever its direction (G, H, P, Q...).
      const placed = placeShape(shape, [0, 0, 0], LETTER_SIZE, false);
      const middle = [0, 1].map((k) => (Math.min(...placed.map((p) => p[k])) + Math.max(...placed.map((p) => p[k]))) / 2);
      return { dom: placed.map((p) => [p[0] - middle[0] + LETTER_CENTER[0], p[1] - middle[1] + LETTER_CENTER[1], p[2]]), sub: null };
    }

    // Word frames from the training data: keep the hands, centred.
    wordFrames(sign) {
      return sign.frames.map((frame) => ({ dom: frame.dom || null, sub: frame.sub || null }));
    }

    // items from SpeakAbleGloss.plan(); returns false if nothing can be shown.
    play(items) {
      const steps = [];
      for (const item of items) {
        if (item.type === 'word' && this.data.words[item.sign]?.frames?.length) {
          const sign = this.data.words[item.sign];
          steps.push({ label: item.label, frames: this.wordFrames(sign), fps: sign.fps || 30 });
        } else {
          const letters = item.type === 'word' ? [...item.label.replace(/[^A-Z]/g, '')] : item.letters;
          letters.forEach((letter) => {
            const frame = this.letterFrame(letter);
            if (frame) steps.push({ label: `${item.label} · ${letter}`, letter, frames: [frame], hold: LETTER_HOLD });
          });
        }
      }
      if (!steps.length) return false;
      this.queue.push(...steps);
      // Never more than about 30 seconds late: older signs are dropped.
      if (this.queue.length > 60) this.queue.splice(0, this.queue.length - 60);
      if (!this.raf) this.start();
      return true;
    }

    start() {
      let step = null;
      let stepStart = 0;
      let from = this.current;
      const ease = (t) => t * t * (3 - 2 * t);
      const mix = (a, b, t) => (a && b ? a.map((p, i) => p.map((v, k) => v + (b[i][k] - v) * t)) : (t < 0.5 ? a : b));
      const blend = (a, b, t) => ({ dom: mix(a.dom, b.dom, t), sub: mix(a.sub, b.sub, t) });
      const tick = (now) => {
        if (!step) {
          step = this.queue.shift();
          stepStart = now;
          if (!step) {
            this.raf = null;
            this.restFrom(from);
            return;
          }
          this.onLabel(step.label, step.letter);
        }
        const elapsed = (now - stepStart) / 1000;
        let frame;
        if (elapsed < MOVE) {
          frame = blend(from, step.frames[0], ease(elapsed / MOVE));
        } else {
          const t = elapsed - MOVE;
          // Faster when many signs are waiting, so the hands keep up with the talk.
          const hurry = this.queue.length > 25 ? 0.5 : this.queue.length > 10 ? 0.75 : 1;
          const duration = step.hold ? step.hold * hurry : step.frames.length / step.fps;
          if (t >= duration) {
            from = step.frames[step.frames.length - 1];
            step = null;
            this.raf = requestAnimationFrame(tick);
            return;
          }
          const position = Math.min(step.frames.length - 1, t * (step.fps || 30));
          const i = Math.floor(position);
          const next = Math.min(step.frames.length - 1, i + 1);
          frame = blend(step.frames[i], step.frames[next], position - i);
        }
        this.current = frame;
        this.apply(frame);
        this.raf = requestAnimationFrame(tick);
      };
      cancelAnimationFrame(this.restRaf);
      this.raf = requestAnimationFrame(tick);
    }

    restFrom(from) {
      const rest = this.restFrame();
      const start = performance.now();
      const ease = (t) => t * t * (3 - 2 * t);
      const tick = (now) => {
        const t = ease(Math.min(1, (now - start) / 450));
        const mix = (a, b) => (a && b ? a.map((p, i) => p.map((v, k) => v + (b[i][k] - v) * t)) : (t < 0.5 ? a : b));
        const frame = { dom: mix(from.dom, rest.dom), sub: mix(from.sub, rest.sub) };
        this.current = frame;
        this.apply(frame);
        if (t < 1) this.restRaf = requestAnimationFrame(tick);
        else this.onLabel('', '');
      };
      this.restRaf = requestAnimationFrame(tick);
    }

    // Replay: forget what was waiting and start again with these items.
    replay(items) {
      this.stop();
      return this.play(items);
    }

    stop() {
      cancelAnimationFrame(this.raf);
      cancelAnimationFrame(this.restRaf);
      this.raf = null;
      this.queue = [];
      this.current = this.restFrame();
      this.apply(this.current);
      this.onLabel('', '');
    }

    dispose() {
      this.stop();
      this.renderer.dispose();
      this.renderer.domElement.remove();
    }
  }

  globalThis.SpeakAbleAvatar = Avatar;
})();
