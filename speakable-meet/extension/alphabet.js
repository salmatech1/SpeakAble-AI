// Built-in ASL alphabet for the avatar: 26 hand shapes made from finger
// positions (straight, bent, closed) so the avatar can fingerspell even before
// lettres.json (real hand shapes from the Kaggle "ASL Alphabet" data) is installed.
// Same format as lettres.json: 21 MediaPipe points, wrist at 0, palm length 1,
// x to the right, y down, negative z towards the viewer.
(() => {
  const MCP = { 1: [-0.3, -0.95, 0], 2: [-0.06, -1.0, 0], 3: [0.17, -0.94, 0], 4: [0.37, -0.83, 0] };
  const LENGTHS = { 1: [0.45, 0.27, 0.22], 2: [0.5, 0.3, 0.23], 3: [0.46, 0.28, 0.22], 4: [0.36, 0.22, 0.2] };
  const THUMB_BASE = [-0.3, -0.28, -0.05];
  const deg = Math.PI / 180;

  // Finger bend at the 3 joints, in degrees (towards the viewer, palm side).
  const STRAIGHT = [0, 0, 0];
  const CLOSED = [90, 100, 70];
  const ROUND = [45, 45, 30];
  const O_BEND = [55, 65, 45];
  const HOOK = [10, 100, 80];
  const TIGHT = [60, 115, 90];

  const add = (a, b) => a.map((v, i) => v + b[i]);
  const scale = (a, k) => a.map((v) => v * k);

  function finger(number, bend, spread) {
    const points = [MCP[number]];
    let angle = 0;
    let point = MCP[number];
    LENGTHS[number].forEach((length, i) => {
      angle += bend[i] * deg;
      const direction = [0, -Math.cos(angle), -Math.sin(angle)];
      point = add(point, scale(direction, length));
      points.push(point);
    });
    // Spread: turn the finger around its knuckle, in the plane of the palm.
    const s = -(spread || 0) * deg;
    const base = MCP[number];
    return points.map((p, i) => {
      if (i === 0) return p;
      const x = p[0] - base[0];
      const y = p[1] - base[1];
      return [base[0] + x * Math.cos(s) - y * Math.sin(s), base[1] + x * Math.sin(s) + y * Math.cos(s), p[2]];
    });
  }

  function thumb(tip) {
    const line = tip.map((v, i) => v - THUMB_BASE[i]);
    const bend = [0, 0, -0.06]; // a small curve towards the viewer
    return [add(add(THUMB_BASE, scale(line, 0.38)), bend), add(add(THUMB_BASE, scale(line, 0.7)), bend), tip];
  }

  function rotate(points, roll, pitch) {
    const r = (roll || 0) * deg;
    const p = (pitch || 0) * deg;
    return points.map(([x, y, z]) => {
      const x1 = x * Math.cos(r) - y * Math.sin(r);
      const y1 = x * Math.sin(r) + y * Math.cos(r);
      return [x1, y1 * Math.cos(p) - z * Math.sin(p), y1 * Math.sin(p) + z * Math.cos(p)];
    });
  }

  // fingers: [index, middle, ring, pinky] = [bend, spread]; thumb: a point,
  // or 'tip:N' to touch the tip of point N.
  function shape({ fingers, thumbTip, roll, pitch, cross }) {
    const chains = fingers.map(([bend, spread], i) => finger(i + 1, bend, spread));
    if (cross) chains[1] = chains[1].map((p, i) => (i ? [p[0] - 0.12 * i, p[1], p[2] - 0.05] : p));
    const flat = [[0, 0, 0], null, null, null, null, ...chains.flat()];
    let tip = thumbTip;
    if (typeof tip === 'string') tip = add(flat[Number(tip.slice(4))], [0, 0, -0.04]);
    const [a, b, c] = thumb(tip);
    flat[1] = THUMB_BASE;
    flat[2] = a;
    flat[3] = b;
    flat[4] = c;
    return rotate(flat, roll, pitch).map((p) => p.map((v) => Math.round(v * 1000) / 1000));
  }

  const C = [CLOSED, 0];
  const S = [STRAIGHT, 0];
  const OUT = [-0.95, -0.62, -0.05];
  const ACROSS = [0.08, -0.6, -0.22];
  const FRONT = [-0.05, -0.62, -0.42];

  const SPECS = {
    A: { fingers: [C, C, C, C], thumbTip: [-0.45, -0.88, -0.12] },
    B: { fingers: [S, S, S, S], thumbTip: ACROSS },
    C: { fingers: [[ROUND, 0], [ROUND, 0], [ROUND, 0], [ROUND, 0]], thumbTip: [-0.55, -0.42, -0.55], roll: -25 },
    D: { fingers: [S, [O_BEND, 0], [O_BEND, 0], [O_BEND, 0]], thumbTip: 'tip:12' },
    E: { fingers: [[TIGHT, 0], [TIGHT, 0], [TIGHT, 0], [TIGHT, 0]], thumbTip: [0.0, -0.5, -0.3] },
    F: { fingers: [[O_BEND, 0], [STRAIGHT, -4], [STRAIGHT, 6], [STRAIGHT, 14]], thumbTip: 'tip:8' },
    G: { fingers: [S, C, C, C], thumbTip: [-0.62, -0.78, -0.08], roll: -90 },
    H: { fingers: [S, S, C, C], thumbTip: ACROSS, roll: -90 },
    I: { fingers: [C, C, C, S], thumbTip: FRONT },
    J: { fingers: [C, C, C, S], thumbTip: FRONT, roll: 25 },
    K: { fingers: [[STRAIGHT, 10], [STRAIGHT, -8], C, C], thumbTip: [-0.2, -1.05, -0.25] },
    L: { fingers: [S, C, C, C], thumbTip: OUT },
    M: { fingers: [C, C, C, C], thumbTip: [0.27, -0.72, -0.4] },
    N: { fingers: [C, C, C, C], thumbTip: [0.06, -0.78, -0.4] },
    O: { fingers: [[O_BEND, 0], [O_BEND, 0], [O_BEND, 0], [O_BEND, 0]], thumbTip: 'tip:12' },
    P: { fingers: [[STRAIGHT, 10], [STRAIGHT, -8], C, C], thumbTip: [-0.2, -1.05, -0.25], roll: -150, pitch: 20 },
    Q: { fingers: [S, C, C, C], thumbTip: [-0.62, -0.78, -0.08], roll: -165, pitch: 20 },
    R: { fingers: [S, S, C, C], thumbTip: 'tip:16', cross: true },
    S: { fingers: [C, C, C, C], thumbTip: FRONT },
    T: { fingers: [C, C, C, C], thumbTip: [-0.18, -0.86, -0.38] },
    U: { fingers: [S, S, C, C], thumbTip: 'tip:16' },
    V: { fingers: [[STRAIGHT, 12], [STRAIGHT, -10], C, C], thumbTip: 'tip:16' },
    W: { fingers: [[STRAIGHT, 14], S, [STRAIGHT, -12], C], thumbTip: 'tip:20' },
    X: { fingers: [[HOOK, 0], C, C, C], thumbTip: 'tip:12' },
    Y: { fingers: [C, C, C, [STRAIGHT, -25]], thumbTip: OUT },
    Z: { fingers: [S, C, C, C], thumbTip: 'tip:12', roll: -20 },
  };

  const letters = {};
  for (const [letter, spec] of Object.entries(SPECS)) letters[letter] = shape(spec);
  globalThis.SpeakAbleAlphabet = letters;
})();
