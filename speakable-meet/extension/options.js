const $ = (id) => document.getElementById(id);
const radio = (name) => document.querySelector(`input[name=${name}]:checked`)?.value;

chrome.storage.sync.get(Object.keys(DEFAULTS)).then((saved) => {
  const value = { ...DEFAULTS, ...saved };
  document.querySelector(`input[name=letterSource][value=${value.letterSource}]`).checked = true;
  document.querySelector(`input[name=listenSource][value=${value.listenSource}]`).checked = true;
  $('apiUrl').value = value.apiUrl;
  $('apiPath').value = value.apiPath;
  $('localUrl').value = value.localUrl;
  $('simulation').checked = value.simulation;
  $('mirrorLetters').checked = value.mirrorLetters;
});

$('save').onclick = async () => {
  await chrome.storage.sync.set({
    letterSource: radio('letterSource') || DEFAULTS.letterSource,
    apiUrl: $('apiUrl').value.trim().replace(/\/+(docs)?\/?$/, '').replace(/\.$/, ''),
    apiPath: $('apiPath').value.trim() || DEFAULTS.apiPath,
    listenSource: radio('listenSource') || DEFAULTS.listenSource,
    localUrl: $('localUrl').value.trim().replace(/\.$/, '') || DEFAULTS.localUrl,
    simulation: $('simulation').checked,
    mirrorLetters: $('mirrorLetters').checked,
  });
  $('saved').textContent = 'Saved. Reload the Meet page (F5).';
  setTimeout(() => { $('saved').textContent = ''; }, 4000);
};
