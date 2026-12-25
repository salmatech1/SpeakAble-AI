// Reads the live captions of Google Meet (the "CC" button): the participants'
// speech as text, made by Google, with nothing to install.
// Meet has no public API for its captions, so this reads the page: the
// captions area is the region labelled "Captions" (or its translation); each
// caption item has the speaker's picture, the name and then the text.
(() => {
  const REGION_LABEL = /aption|sous-titre|subt[ií]tulo|untertitel|sottotitol|legenda|ondertitel|字幕|자막|ترجمة|الترجمة/i;
  const BUTTON_LABEL = /aption|sous-titre|subt[ií]tulo|untertitel|sottotitol|legenda|ondertitel/i;
  const SELF = /^(you|vous|vos|tú|tu|du|sie|tu stesso|você|jij|أنت)$/i;
  const SETTLE_MS = 1300; // a sentence is complete when its text stops changing

  function findRegion() {
    for (const element of document.querySelectorAll('[role="region"][aria-label]')) {
      if (REGION_LABEL.test(element.getAttribute('aria-label'))) return element;
    }
    return null;
  }

  // Meet's own button: "Turn on captions" / "Activer les sous-titres" (not the
  // captions settings button).
  const SWITCH_LABEL = /(turn (on|off)|show|hide|activer|d[ée]sactiver|afficher|masquer|activar|desactivar|einschalten|ausschalten|attiva|disattiva|ativar|desativar)/i;
  function findButton() {
    const buttons = [...document.querySelectorAll('button[aria-label]')]
      .filter((button) => BUTTON_LABEL.test(button.getAttribute('aria-label')));
    return buttons.find((button) => SWITCH_LABEL.test(button.getAttribute('aria-label')))
      || buttons.find((button) => button.hasAttribute('aria-pressed'))
      || null;
  }

  const OFF_LABEL = /(turn off|hide|d[ée]sactiver|masquer|desactivar|ausschalten|disattiva|desativar)/i;

  // Captions on: the region is there, or Meet's button offers to turn them off.
  function captionsShown() {
    if (findRegion()) return true;
    const button = findButton();
    if (!button) return false;
    if (button.getAttribute('aria-pressed') === 'true') return true;
    return OFF_LABEL.test(button.getAttribute('aria-label'));
  }

  function turnOn() {
    if (captionsShown()) return true; // never click when they are on

    const button = findButton();
    if (!button) return false;
    button.click();
    return true;
  }

  // Elements holding text directly (the speaker name, pieces of the caption).
  const leaves = (node) => [...node.querySelectorAll('*')]
    .filter((el) => !el.firstElementChild && el.tagName !== 'IMG' && el.textContent.trim());

  // One caption item -> {speaker, text}: the name comes first, then the text.
  function readItem(item) {
    const parts = leaves(item);
    const speaker = parts.length > 1 ? parts[0].textContent.trim() : '';
    let text = item.textContent.replace(/\s+/g, ' ').trim();
    if (speaker && text.startsWith(speaker)) text = text.slice(speaker.length);
    return { speaker, text: text.trim() };
  }

  function items(region) {
    // An item: the smallest block around a speaker picture that holds both
    // the name and the text. Without pictures: the children of the region's list.
    const found = new Set();
    for (const img of region.querySelectorAll('img')) {
      let node = img.parentElement;
      while (node && node !== region && leaves(node).length < 2) node = node.parentElement;
      if (node && node !== region) found.add(node);
    }
    if (found.size) return [...found];
    const list = region.firstElementChild || region;
    return [...list.children];
  }

  // Keeps, for each caption item, what was already sent, so that only the new
  // words are signed when Meet completes or corrects a sentence.
  class Reader {
    constructor({ onPartial, onFinal, onState }) {
      this.onPartial = onPartial;
      this.onFinal = onFinal;
      this.onState = onState;
      this.state = new WeakMap();
      this.timer = null;
      this.lastState = '';
    }

    start() {
      this.stop();
      this.timer = setInterval(() => this.check(), 300);
      this.check();
    }

    stop() {
      clearInterval(this.timer);
      this.timer = null;
    }

    setState(state) {
      if (state !== this.lastState) {
        this.lastState = state;
        this.onState(state);
      }
    }

    check() {
      const region = findRegion();
      if (!region) {
        // Meet may create the captions area only when someone speaks.
        this.setState(captionsShown() ? 'waiting' : findButton() ? 'off' : 'no-button');
        return;
      }
      this.setState('on');
      const now = Date.now();
      let partial = '';
      for (const item of items(region)) {
        const { speaker, text } = readItem(item);
        if (!text || SELF.test(speaker)) continue;
        let entry = this.state.get(item);
        if (!entry) {
          entry = { text: '', changed: now, sent: '' };
          this.state.set(item, entry);
        }
        if (text !== entry.text) {
          entry.text = text;
          entry.changed = now;
        }
        const fresh = newWords(entry.sent, entry.text);
        if (!fresh) continue;
        if (now - entry.changed >= SETTLE_MS) {
          entry.sent = entry.text;
          this.onFinal({ speaker, text: fresh });
        } else {
          partial = fresh;
        }
      }
      this.onPartial(partial);
    }
  }

  // The words of `text` after what was already sent. Meet completes and
  // corrects the sentence, and drops its beginning when it gets long: find
  // where the last words already sent are, and keep what follows.
  const words = (text) => text.split(' ').filter(Boolean);
  const plain = (word) => word.toLowerCase().replace(/[^\p{L}\p{N}']/gu, '');

  function newWords(sent, text) {
    const b = words(text);
    if (!sent) return b.join(' ');
    const a = words(sent).map(plain);
    const bb = b.map(plain);
    for (let size = Math.min(5, a.length); size >= 1; size--) {
      const tail = a.slice(-size);
      for (let start = bb.length - size; start >= 0; start--) {
        if (tail.every((w, i) => bb[start + i] === w)) return b.slice(start + size).join(' ');
      }
    }
    return b.join(' ');
  }

  globalThis.SpeakAbleCaptions = { Reader, turnOn, captionsShown, newWords, findRegion };
})();
