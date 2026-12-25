// Turns what the participants said into a list of signs for the avatar:
// known words become a sign of the vocabulary, other words are fingerspelled.
// Small words that ASL does not sign separately (the, a, is...) are left out.
(() => {
  // ASL leaves out articles and "to be"; fillers are only noise.
  const FILLERS = new Set(['um', 'uh', 'huh', 'oh', 'hmm', 'mm', 'ah', 'eh', 'er', 'mhm', 'uhm']);
  const SKIP = new Set([...FILLERS, 'the', 'a', 'an', 'is', 'are', 'am', 'was', 'were', 'be', 'been']);

  // vocabulary: { sign: { text, words: ["thank you", "thanks"] } }
  function makeIndex(vocabulary) {
    const index = new Map();
    for (const [sign, entry] of Object.entries(vocabulary || {})) {
      for (const phrase of entry.words || []) index.set(phrase.toLowerCase(), sign);
    }
    return index;
  }

  function plan(text, vocabulary, letters) {
    const index = makeIndex(vocabulary);
    const longest = Math.max(1, ...[...index.keys()].map((phrase) => phrase.split(' ').length));
    const words = String(text || '').toLowerCase().normalize('NFD').replace(/[^a-z' ]+/g, ' ')
      .split(/\s+/).map((word) => word.replace(/'/g, '')).filter(Boolean);
    const items = [];
    for (let i = 0; i < words.length;) {
      let matched = false;
      for (let size = Math.min(longest, words.length - i); size >= 1; size--) {
        const phrase = words.slice(i, i + size).join(' ');
        if (index.has(phrase)) {
          items.push({ type: 'word', sign: index.get(phrase), label: phrase.toUpperCase() });
          i += size;
          matched = true;
          break;
        }
      }
      if (matched) continue;
      const word = words[i++];
      if (SKIP.has(word)) continue;
      const spelled = [...word.toUpperCase()].filter((letter) => !letters || letters[letter]);
      if (spelled.length) items.push({ type: 'spell', letters: spelled, label: word.toUpperCase() });
    }
    return items;
  }

  // True when the speech result is only noise (e.g. "huh"): nothing to show.
  function isNoise(text) {
    const words = String(text || '').toLowerCase().split(/\s+/).filter(Boolean);
    return words.length === 0 || words.every((word) => FILLERS.has(word.replace(/[^a-z]/g, '')));
  }

  globalThis.SpeakAbleGloss = { plan, isNoise };
})();
