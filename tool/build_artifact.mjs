// Lays out the web build for a claude.ai Artifact in build/artifact:
//   flutter build web --release
//   node tool/build_artifact.mjs
// An Artifact page may only load its own files (and scripts from a few
// CDNs), so: no flutter.js loader (it needs a service worker and module
// imports), CanvasKit as a plain script, and the fonts Flutter would fetch
// from fonts.gstatic.com (Roboto, Noto Sans KR) copied in. Prints the file
// list to publish. Fonts are cached in build/font_cache.
import { copyFileSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { dirname, join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';

const project = join(fileURLToPath(new URL('.', import.meta.url)), '..');
const web = join(project, 'build', 'web');
const out = join(project, 'build', 'artifact');
const cache = join(project, 'build', 'font_cache');

rmSync(out, { recursive: true, force: true });
const put = (path, data) => {
  mkdirSync(dirname(join(out, path)), { recursive: true });
  writeFileSync(join(out, path), data);
};
const copy = (from, to = from) => {
  mkdirSync(dirname(join(out, to)), { recursive: true });
  copyFileSync(join(web, from), join(out, to));
};
const files = (dir) => readdirSync(dir).flatMap((n) => (statSync(join(dir, n)).isDirectory() ? files(join(dir, n)) : [join(dir, n)]));

// The app and its assets (AssetManifest.bin is for the phone apps only and
// is not a type Artifacts serve).
copy('main.dart.js');
const audio = {};
copy('icons/Icon-192.png');
for (const f of files(join(web, 'assets'))) {
  const path = relative(web, f).replaceAll('\\', '/');
  // Recorded pronunciations go in one bundle (an Artifact holds at most
  // 511 files); the page hands them to <audio> from there.
  if (path.endsWith('.mp3')) audio[path] = readFileSync(f).toString('base64');
  else if (!path.endsWith('AssetManifest.bin')) copy(path);
}

// An Artifact serves at most 16 MB per file: split the bundle.
const bundles = [{}];
let size = 0;
for (const [path, b64] of Object.entries(audio)) {
  if (size + b64.length > 12e6) {
    bundles.push({});
    size = 0;
  }
  bundles.at(-1)[path] = b64;
  size += b64.length;
}
bundles.forEach((b, i) => put(`audio/bundle-${i}.json`, JSON.stringify(b)));

// CanvasKit without module import.
const canvasKit = readFileSync(join(web, 'canvaskit', 'canvaskit.js'), 'utf8')
  .replaceAll('import.meta.url', 'location.href')
  .replace(/export default CanvasKitInit;\s*$/, 'window.CanvasKitInit = CanvasKitInit;');
if (!canvasKit.includes('window.CanvasKitInit')) throw new Error('canvaskit.js changed shape; update tool/build_artifact.mjs');
put('canvaskit/canvaskit_classic.js', canvasKit);
copy('canvaskit/canvaskit.wasm');

// Fonts the engine asks fonts.gstatic.com for: Roboto, every Noto Sans KR
// piece and every Noto Color Emoji piece (about 2 MB; without them 🎯, 🎉
// and the like show as empty boxes). It loads only the pieces the text on
// screen needs.
const main = readFileSync(join(web, 'main.dart.js'), 'utf8');
const fontPaths = [
  ...new Set(main.match(/(?:roboto|notosanskr|notocoloremoji)\/v\d+\/[\w-]+(?:\.\d+)?\.woff2/g)),
  // The pieces the language names (日本語, 简体中文) need; the rest of the
  // Chinese and Japanese fonts are left out to keep the Artifact small.
  'notosanssc/v37/k3kCo84MPvpLmixcA63oeAL7Iqp5IZJF9bmaG9_FnYkldv7JjxkkgFsFSSOPMOkySAZ73y9ViAt3acb8NexQ2w.117.woff2',
  'notosanssc/v37/k3kCo84MPvpLmixcA63oeAL7Iqp5IZJF9bmaG9_FnYkldv7JjxkkgFsFSSOPMOkySAZ73y9ViAt3acb8NexQ2w.118.woff2',
  'notosanstc/v36/-nFuOG829Oofr2wohFbTp9ifNAn722rq0MXz76Cy_C8mrWSt1KeqzFVoizG-KdWhyhvKuGOf8EUcrq3YKp7nxxk.113.woff2',
  'notosanshk/v32/nKKF-GM_FYFRJvXzVXaAPe97P1KHynJFP716qHB--oD7kYrUzT7-NvA3pTohjc3XVtNXX8A7gG1LO2KAPAw.113.woff2',
  'notosansjp/v53/-F6jfjtqLzI2JPCgQBnw7HFyzSD-AsregP8VFBEj756wwr4v0qHnANADNsISRDl2PRkiiWsg.116.woff2',
];
for (const path of fontPaths) {
  const cached = join(cache, path);
  if (!existsSync(cached)) {
    const res = await fetch('https://fonts.gstatic.com/s/' + path);
    if (!res.ok) throw new Error(`${res.status} for ${path}`);
    mkdirSync(dirname(cached), { recursive: true });
    writeFileSync(cached, Buffer.from(await res.arrayBuffer()));
  }
  put('fonts/' + path, readFileSync(cached));
}

// Korean text-reader data for the camera tab. Tesseract asks for
// <langPath>/kor.traineddata.gz, a type Artifacts don't serve, so it is
// published as ocr/kor.wasm and the page points langPath at that file with
// a query string the rest of the request ends up in (signswipeOcr below).
// Only Korean: one langPath can name one file (Korean data reads Latin
// letters and digits too).
const ocr = join(cache, '..', 'ocr_cache', 'kor.traineddata.gz');
if (!existsSync(ocr)) {
  const res = await fetch('https://cdn.jsdelivr.net/npm/@tesseract.js-data/kor/4.0.0_best_int/kor.traineddata.gz');
  if (!res.ok) throw new Error(`${res.status} for the Korean OCR data`);
  mkdirSync(dirname(ocr), { recursive: true });
  writeFileSync(ocr, Buffer.from(await res.arrayBuffer()));
}
put('ocr/kor.wasm', readFileSync(ocr));

// The community, kept by the page in the artifact's storage (no server).
const community = readFileSync(join(project, 'tool', 'artifact_community.js'), 'utf8');

const built = new Date().toLocaleString('ko-KR', { hour12: false });
put('index.html', `<title>Signo</title>
<meta name="claude:viewport-fit-sides" content="cover">
<style>
  :root { --bg: #0B0E0C; --fg: #F2F4F1; --muted: #9BA59E; --ring: #29332D; --lime: #4EDB68; --error: #FCA5A5; color-scheme: dark; }
  html, body { height: 100%; background: var(--bg); color: var(--fg); }
  #loading { position: fixed; inset: 0; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 14px;
    padding-left: max(16px, env(safe-area-inset-left, 0px)); padding-right: max(16px, env(safe-area-inset-right, 0px));
    background: var(--bg); font-family: system-ui, 'Malgun Gothic', 'Apple SD Gothic Neo', sans-serif; text-align: center; }
  #loading img { width: 72px; height: 72px; border-radius: 18px; }
  #loading b { font-size: 20px; }
  #loading span { color: var(--muted); font-size: 14px; line-height: 1.5; }
  #loading code { color: var(--error); font-size: 12px; max-width: 36em; overflow-wrap: anywhere; white-space: pre-wrap; }
  #loading i { width: 28px; height: 28px; border: 3px solid var(--ring); border-top-color: var(--lime); border-radius: 50%; animation: spin .9s linear infinite; }
  @keyframes spin { to { transform: rotate(360deg); } }
  @media (prefers-reduced-motion: reduce) { #loading i { animation: none; } }
</style>
<div id="loading">
  <img src="icons/Icon-192.png" alt="">
  <b>Signo</b>
  <i></i>
  <span>앱을 여는 중이에요.<br>Opening the app…<br>빌드 ${built}</span>
  <code id="error" hidden></code>
</div>
<script>
  // Shows why the app did not start, instead of spinning forever.
  const showError = (what) => {
    const box = document.getElementById('error');
    if (!box || !document.getElementById('loading')) return;
    box.hidden = false;
    box.textContent += (box.textContent ? '\\n' : '') + String(what).slice(0, 400);
  };
  window.addEventListener('error', (e) => showError(e.message || e.error));
  window.addEventListener('unhandledrejection', (e) => showError(e.reason && (e.reason.message || e.reason)));
  window.addEventListener('flutter-first-frame', () => document.getElementById('loading')?.remove());
  window.flutterConfiguration = { fontFallbackBaseUrl: new URL('fonts/', location.href).href };
  // Recorded pronunciations from audio/bundle-N.json, as blob URLs for <audio>.
  const voices = new Map();
  for (let i = 0; i < ${bundles.length}; i++) fetch('audio/bundle-' + i + '.json').then((r) => r.json()).then((files) => {
    for (const [path, b64] of Object.entries(files)) {
      const s = atob(b64), bytes = new Uint8Array(s.length);
      for (let i = 0; i < s.length; i++) bytes[i] = s.charCodeAt(i);
      voices.set(path, URL.createObjectURL(new Blob([bytes], { type: 'audio/mpeg' })));
    }
  }).catch(() => {});
  const srcProp = Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype, 'src');
  Object.defineProperty(HTMLMediaElement.prototype, 'src', {
    get() { return srcProp.get.call(this); },
    set(value) {
      const m = /assets\\/assets\\/audio\\/[^?#]+\\.mp3/.exec(String(value));
      srcProp.set.call(this, m && voices.has(m[0]) ? voices.get(m[0]) : value);
    },
  });
  window.signswipeOcr = { langs: 'kor', langPath: new URL('ocr/kor.wasm?p=', location.href).href };
</script>
<script src="canvaskit/canvaskit_classic.js"></script>
<script>
  window.flutterCanvasKitLoaded = (async () => {
    const wasm = await (await fetch('canvaskit/canvaskit.wasm')).arrayBuffer();
    const ck = await CanvasKitInit({
      instantiateWasm: (imports, done) => {
        WebAssembly.instantiate(wasm, imports).then((r) => done(r.instance, r.module), showError);
        return {};
      },
    });
    return (window.flutterCanvasKit = ck);
  })();
  window.flutterCanvasKitLoaded.catch(showError);
</script>
<script>
${community}</script>
<script src="main.dart.js"></script>
`);

const list = files(out).map((f) => relative(out, f).replaceAll('\\', '/')).filter((p) => p !== 'index.html').sort();
writeFileSync(join(project, 'build', 'artifact_files.json'), JSON.stringify(list));
console.log(`${list.length} files, ${fontPaths.length} fonts, built ${built}`);
