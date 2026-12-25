// Salma's letter model, run inside the extension (no server needed).
//  - preprocess(): same steps as asl_module/preprocessing.py
//  - LetterModel: the scikit-learn model exported by outils/exporter_lettres.py:
//    an SVC (RBF kernel), with the StandardScaler before it when there is one. predict() gives the same letter as sklearn
//    predict() (one-against-one votes) and the same confidence as
//    predict_proba() (libsvm pairwise probabilities).
(() => {
  function preprocess(points, handedness) {
    const wrist = points[0];
    const moved = points.map((p) => [p[0] - wrist[0], p[1] - wrist[1], p[2] - wrist[2]]);
    const scale = Math.hypot(...moved[9]);
    const scaled = scale > 0 ? moved.map((p) => p.map((v) => v / scale)) : moved;
    if (handedness === 'Left') scaled.forEach((p) => { p[0] *= -1; });
    return scaled.flat();
  }

  function sigmoid(decision, a, b) {
    const f = decision * a + b;
    return f >= 0 ? Math.exp(-f) / (1 + Math.exp(-f)) : 1 / (1 + Math.exp(f));
  }

  // libsvm multiclass_probability (Wu, Lin and Weng, method 2).
  function coupling(r, k) {
    const Q = Array.from({ length: k }, () => new Array(k).fill(0));
    const p = new Array(k).fill(1 / k);
    const Qp = new Array(k).fill(0);
    for (let t = 0; t < k; t++) {
      for (let j = 0; j < k; j++) {
        if (j === t) continue;
        Q[t][t] += r[j][t] * r[j][t];
        Q[t][j] = -r[j][t] * r[t][j];
      }
    }
    const eps = 0.005 / k;
    for (let iter = 0; iter < Math.max(100, k); iter++) {
      let pQp = 0;
      for (let t = 0; t < k; t++) {
        Qp[t] = 0;
        for (let j = 0; j < k; j++) Qp[t] += Q[t][j] * p[j];
        pQp += p[t] * Qp[t];
      }
      let maxError = 0;
      for (let t = 0; t < k; t++) maxError = Math.max(maxError, Math.abs(Qp[t] - pQp));
      if (maxError < eps) break;
      for (let t = 0; t < k; t++) {
        const diff = (-Qp[t] + pQp) / Q[t][t];
        p[t] += diff;
        pQp = (pQp + diff * (diff * Q[t][t] + 2 * Qp[t])) / (1 + diff) / (1 + diff);
        for (let j = 0; j < k; j++) {
          Qp[j] = (Qp[j] + diff * Q[t][j]) / (1 + diff);
          p[j] /= 1 + diff;
        }
      }
    }
    return p;
  }

  class LetterModel {
    constructor(data) {
      this.classes = data.classes;
      this.gamma = data.gamma;
      this.vectors = data.support_vectors.map((v) => Float64Array.from(v));
      this.coef = data.dual_coef;
      this.intercept = data.intercept;
      this.probA = data.prob_a;
      this.probB = data.prob_b;
      this.threshold = data.threshold ?? 0.7;
      this.float32 = Boolean(data.float32);
      this.scaler = data.scaler || null;
      this.start = [];
      let total = 0;
      for (const count of data.n_support) { this.start.push(total); total += count; }
      this.count = data.n_support;
    }

    // The 63 values as the model sees them: float32 like Salma's classifier.py
    // (when asked), then (x - mean) / scale like her StandardScaler.
    prepare(features) {
      const f = this.float32 ? Math.fround : (v) => v;
      let x = features.map((v) => f(v));
      if (this.scaler) {
        const { mean, scale } = this.scaler;
        x = x.map((v, i) => f(f(v - mean[i]) / scale[i]));
      }
      return x;
    }

    predict(raw) {
      const features = this.prepare(raw);
      const k = this.classes.length;
      const kernel = this.vectors.map((v) => {
        let sum = 0;
        for (let i = 0; i < v.length; i++) { const d = v[i] - features[i]; sum += d * d; }
        return Math.exp(-this.gamma * sum);
      });
      const votes = new Array(k).fill(0);
      const r = Array.from({ length: k }, () => new Array(k).fill(0));
      let pair = 0;
      for (let i = 0; i < k; i++) {
        for (let j = i + 1; j < k; j++) {
          let sum = 0;
          for (let n = 0; n < this.count[i]; n++) sum += this.coef[j - 1][this.start[i] + n] * kernel[this.start[i] + n];
          for (let n = 0; n < this.count[j]; n++) sum += this.coef[i][this.start[j] + n] * kernel[this.start[j] + n];
          const decision = sum + this.intercept[pair];
          votes[decision > 0 ? i : j] += 1;
          const prob = Math.min(Math.max(sigmoid(decision, this.probA[pair], this.probB[pair]), 1e-7), 1 - 1e-7);
          r[i][j] = prob;
          r[j][i] = 1 - prob;
          pair += 1;
        }
      }
      const probabilities = coupling(r, k);
      let best = 0;
      for (let i = 1; i < k; i++) if (votes[i] > votes[best]) best = i;
      const confidence = Math.max(...probabilities);
      return {
        sign: this.classes[best],
        confidence: Math.round(confidence * 10000) / 10000,
        status: confidence >= this.threshold ? 'confirmed' : 'uncertain',
        probabilities,
      };
    }
  }

  globalThis.SpeakAbleLetters = { preprocess, LetterModel };
})();
