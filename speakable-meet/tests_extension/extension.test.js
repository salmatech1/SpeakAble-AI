// Tests of the extension code that runs without a browser:
//   node --test tests_extension/extension.test.js
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');

const EXT = path.join(__dirname, '..', 'extension');
for (const file of ['lettres.js', 'captions.js', 'gloss.js', 'alphabet.js']) require(path.join(EXT, file));

test('letters: same letter and confidence as scikit-learn (Salma\'s model)', () => {
  const data = JSON.parse(fs.readFileSync(path.join(EXT, 'models', 'lettres_svm.json')));
  const cases = JSON.parse(fs.readFileSync(path.join(__dirname, 'cas_sklearn.json')));
  if (data.source !== cases.model) return; // another model installed: these cases do not apply
  const model = new SpeakAbleLetters.LetterModel(data);
  cases.X.forEach((x, i) => {
    const result = model.predict(x);
    assert.strictEqual(result.sign, cases.pred[i]);
    result.probabilities.forEach((p, j) => assert.ok(Math.abs(p - cases.proba[i][j]) < 1e-4));
  });
});

test('letters: preprocessing like asl_module/preprocessing.py', () => {
  const points = Array.from({ length: 21 }, (_, i) => [0.5 + i * 0.01, 0.6 - i * 0.02, i * 0.001]);
  const right = SpeakAbleLetters.preprocess(points, 'Right');
  const left = SpeakAbleLetters.preprocess(points, 'Left');
  assert.strictEqual(right.length, 63);
  assert.deepStrictEqual(right.slice(0, 3), [0, 0, 0]);
  const p9 = right.slice(27, 30);
  assert.ok(Math.abs(Math.hypot(...p9) - 1) < 1e-9);
  assert.ok(Math.abs(left[27] + right[27]) < 1e-12); // x mirrored for a left hand
});

test('letters: the model file lists its letters and a threshold', () => {
  const data = JSON.parse(fs.readFileSync(path.join(EXT, 'models', 'lettres_svm.json')));
  assert.ok(data.classes.length >= 5);
  assert.strictEqual(data.support_vectors[0].length, 63);
  assert.strictEqual(data.threshold, 0.7);
});

test('captions: only the new words are signed', () => {
  const next = SpeakAbleCaptions.newWords;
  assert.strictEqual(next('', 'Hello how'), 'Hello how');
  assert.strictEqual(next('Hello how', 'Hello how are you'), 'are you');
  assert.strictEqual(next('Hello how are you', 'Hello, how are you?'), '');
  assert.strictEqual(next('Hello how are you', 'are you doing today'), 'doing today'); // start dropped by Meet
});

test('gloss: unknown words are fingerspelled, fillers are noise', () => {
  const plan = SpeakAbleGloss.plan('Hello, how are you?', {}, SpeakAbleAlphabet);
  assert.deepStrictEqual(plan.map((item) => item.label), ['HELLO', 'HOW', 'YOU']);
  assert.ok(SpeakAbleGloss.isNoise('uh huh'));
  assert.ok(!SpeakAbleGloss.isNoise('the meeting'));
  const words = SpeakAbleGloss.plan('thank you', { thankyou: { words: ['thank you'] } }, SpeakAbleAlphabet);
  assert.deepStrictEqual(words, [{ type: 'word', sign: 'thankyou', label: 'THANK YOU' }]);
});

test('alphabet: 26 hand shapes of 21 points', () => {
  assert.strictEqual(Object.keys(SpeakAbleAlphabet).length, 26);
  for (const shape of Object.values(SpeakAbleAlphabet)) assert.strictEqual(shape.length, 21);
});

test('letters: StandardScaler and float32 applied like Salma\'s classifier', () => {
  const base = { classes: ['A', 'B'], gamma: 1, n_support: [1, 1], support_vectors: [[0], [1]], dual_coef: [[1, -1]],
    intercept: [0], prob_a: [-1], prob_b: [0] };
  const plain = new SpeakAbleLetters.LetterModel(base);
  assert.deepStrictEqual(plain.prepare([0.1]), [0.1]); // old model: no scaler
  const scaled = new SpeakAbleLetters.LetterModel({ ...base, scaler: { mean: [2], scale: [4] }, float32: true });
  assert.deepStrictEqual(scaled.prepare([0.1]), [Math.fround(Math.fround(Math.fround(0.1) - 2) / 4)]);
  const data = JSON.parse(fs.readFileSync(path.join(EXT, 'models', 'lettres_svm.json')));
  if (data.scaler) {
    assert.strictEqual(data.scaler.mean.length, 63);
    assert.strictEqual(data.scaler.scale.length, 63);
  }
});
