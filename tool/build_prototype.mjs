// Packs the web build into one HTML file that opens by double-clicking:
//   flutter build web --release
//   node tool/build_prototype.mjs            (writes docs/prototype.html)
// A Flutter web app cannot load its files from file://, so every file the app
// needs (code, CanvasKit, assets) is embedded and served from memory by
// replacing fetch; the wav files go to <audio> as blob URLs. Korean glyphs
// still come from Google Fonts, so the first open needs the internet.
import { readFileSync, readdirSync, statSync, writeFileSync } from 'node:fs';
import { join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';

const project = join(fileURLToPath(new URL('.', import.meta.url)), '..');
const web = join(project, 'build', 'web');
const out = join(project, process.argv[2] ?? 'docs/prototype.html');

const files = (dir) => readdirSync(dir).flatMap((name) => {
  const path = join(dir, name);
  return statSync(path).isDirectory() ? files(path) : [path];
});
const embedded = {};
for (const path of files(join(web, 'assets'))) embedded[relative(web, path).replaceAll('\\', '/')] = readFileSync(path).toString('base64');
embedded['canvaskit/canvaskit.wasm'] = readFileSync(join(web, 'canvaskit', 'canvaskit.wasm')).toString('base64');

// CanvasKit ships as an ES module, which file:// cannot import: make it a
// plain script that leaves CanvasKitInit on window.
const canvasKit = readFileSync(join(web, 'canvaskit', 'canvaskit.js'), 'utf8')
  .replaceAll('import.meta.url', 'location.href')
  .replace(/export default CanvasKitInit;\s*$/, 'window.CanvasKitInit = CanvasKitInit;');
if (!canvasKit.includes('window.CanvasKitInit')) throw new Error('canvaskit.js changed shape; update tool/build_prototype.mjs');
const main = readFileSync(join(web, 'main.dart.js'), 'utf8');
const script = (code) => `<script>${code.replace(/<\/script/gi, '<\\/script')}</script>\n`;
const icon = readFileSync(join(web, 'icons', 'Icon-192.png')).toString('base64');
const built = new Date().toLocaleString('ko-KR', { hour12: false });

const boot = `
const ASSETS = ${JSON.stringify(embedded)};
const decoded = new Map();
const bytes = (key) => {
  let b = decoded.get(key);
  if (!b) {
    const s = atob(ASSETS[key]);
    b = new Uint8Array(s.length);
    for (let i = 0; i < s.length; i++) b[i] = s.charCodeAt(i);
    decoded.set(key, b);
  }
  return b;
};
const TYPES = { json: 'application/json', jpg: 'image/jpeg', png: 'image/png', wav: 'audio/wav', mp3: 'audio/mpeg', otf: 'font/otf', wasm: 'application/wasm' };
const typeOf = (key) => TYPES[key.split('.').pop()] || 'application/octet-stream';
const dir = location.href.replace(/[?#].*$/, '').replace(/[^/]*$/, '');
const keyOf = (url) => {
  try {
    const u = new URL(url, location.href).href.replace(/[?#].*$/, '');
    if (!u.startsWith(dir)) return null;
    const key = decodeURIComponent(u.slice(dir.length));
    return key in ASSETS ? key : null;
  } catch (e) { return null; }
};
const realFetch = window.fetch.bind(window);
window.fetch = (input, init) => {
  const key = keyOf(typeof input === 'string' ? input : input.url ?? String(input));
  if (key == null) return realFetch(input, init);
  return Promise.resolve(new Response(bytes(key), { status: 200, headers: { 'Content-Type': typeOf(key) } }));
};
const blobs = new Map();
const srcProp = Object.getOwnPropertyDescriptor(HTMLMediaElement.prototype, 'src');
Object.defineProperty(HTMLMediaElement.prototype, 'src', {
  get() { return srcProp.get.call(this); },
  set(value) {
    const key = keyOf(value);
    if (key != null && !blobs.has(key)) blobs.set(key, URL.createObjectURL(new Blob([bytes(key)], { type: typeOf(key) })));
    srcProp.set.call(this, key != null ? blobs.get(key) : value);
  },
});
`;

const html = `<!DOCTYPE html>
<html lang="ko">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="description" content="SignSwipe prototype: the real app in one file, built ${built}">
<title>SignSwipe Prototype</title>
<link rel="icon" type="image/png" href="data:image/png;base64,${icon}">
<style>
  html, body { margin: 0; height: 100%; background: #0B0E0C; }
  #loading { position: fixed; inset: 0; display: flex; flex-direction: column; align-items: center; justify-content: center;
    gap: 14px; background: #0B0E0C; color: #F2F4F1; font-family: system-ui, 'Malgun Gothic', 'Apple SD Gothic Neo', sans-serif; text-align: center; }
  #loading img { width: 72px; height: 72px; border-radius: 18px; }
  #loading b { font-size: 20px; }
  #loading span { color: #9BA59E; font-size: 14px; line-height: 1.5; }
  #loading i { width: 28px; height: 28px; border: 3px solid #29332D; border-top-color: #4EDB68; border-radius: 50%; animation: spin 0.9s linear infinite; }
  @keyframes spin { to { transform: rotate(360deg); } }
</style>
</head>
<body>
<div id="loading">
  <img src="data:image/png;base64,${icon}" alt="">
  <b>SignSwipe</b>
  <i></i>
  <span>앱을 여는 중이에요.<br>Opening the app…<br>빌드: ${built}</span>
</div>
<script>window.addEventListener('flutter-first-frame', () => document.getElementById('loading')?.remove());</script>
${script(boot)}${script(canvasKit)}${script(`window.flutterCanvasKitLoaded = CanvasKitInit({
  instantiateWasm: (imports, done) => {
    WebAssembly.instantiate(bytes('canvaskit/canvaskit.wasm'), imports).then((r) => done(r.instance, r.module));
    return {};
  },
}).then((ck) => (window.flutterCanvasKit = ck));`)}${script(main)}</body>
</html>
`;
writeFileSync(out, html);
console.log(`Wrote ${relative(project, out)} (${(html.length / 1048576).toFixed(1)} MB, built ${built}).`);
