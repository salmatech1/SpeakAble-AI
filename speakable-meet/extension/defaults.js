// Default settings. They can be changed in the options page of the extension.
// With these defaults the extension works alone: nothing else to install.
const DEFAULTS = {
  letterSource: 'builtin',            // 'builtin': Salma's model inside the extension (offline)
                                      // 'api': an online copy of her API (Colab / ngrok)
  apiUrl: '',                         // address of the online API, when letterSource is 'api'
  apiPath: '/recognition/predict24',  // route of the online API
  listenSource: 'captions',           // 'captions': Google Meet captions (nothing to install)
                                      // 'server': SpeakAble local server (Vosk, advanced)
  localUrl: 'http://127.0.0.1:8770',  // SpeakAble local server address (advanced mode only)
  mirrorLetters: true,                // mirror the letter photos (as the model expects)
  simulation: false,                  // fake letters and words, for a demo without camera
};
