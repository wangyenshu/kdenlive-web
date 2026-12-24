/* Host page of the Kdenlive WebAssembly port: loading, virtual file system, import, export and storage.
 * SPDX-License-Identifier: GPL-3.0-only OR LicenseRef-KDE-Accepted-GPL */
'use strict';
const HOME = '/home/web_user';
const MEDIA = HOME + '/Media';
const PERSISTED = [HOME + '/.config', HOME + '/.local', HOME + '/Videos', HOME + '/Documents'];
const IN_MEMORY_LIMIT = (+new URLSearchParams(location.search).get('memlimit') || 256) * 1048576; // larger files are read on demand
const IN_MEMORY_TOTAL = 4 * IN_MEMORY_LIMIT;
const CHUNK = 1048576, CACHE_CHUNKS = 96;
const $ = id => document.getElementById(id);
let Module, FS;

/* ---------- media files ---------- */
function readBlobSync(blob) {
  const url = URL.createObjectURL(blob);
  try {
    const x = new XMLHttpRequest();
    x.open('GET', url, false);
    x.overrideMimeType('text/plain; charset=x-user-defined');
    x.send();
    const s = x.responseText, out = new Uint8Array(s.length);
    for (let i = 0; i < s.length; i++) out[i] = s.charCodeAt(i) & 255;
    return out;
  } finally { URL.revokeObjectURL(url); }
}
class ChunkedFile {
  constructor(file) { this.file = file; this.cache = new Map(); this.pending = new Set(); }
  store(i, data) {
    this.cache.delete(i); this.cache.set(i, data);
    if (this.cache.size > CACHE_CHUNKS) this.cache.delete(this.cache.keys().next().value);
  }
  ahead(i) { // read-ahead of the next four chunks
    for (let k = i + 1; k <= i + 4 && k * CHUNK < this.file.size; k++) {
      if (this.cache.has(k) || this.pending.has(k)) continue;
      this.pending.add(k);
      this.file.slice(k * CHUNK, (k + 1) * CHUNK).arrayBuffer()
        .then(b => this.store(k, new Uint8Array(b)), () => {}).finally(() => this.pending.delete(k));
    }
  }
  read(target, offset, length, position) {
    let done = 0;
    while (done < length && position + done < this.file.size) {
      const p = position + done, i = Math.floor(p / CHUNK);
      let c = this.cache.get(i);
      if (!c) { c = readBlobSync(this.file.slice(i * CHUNK, (i + 1) * CHUNK)); this.store(i, c); }
      const a = p - i * CHUNK, n = Math.min(c.length - a, length - done);
      if (n <= 0) break;
      target.set(c.subarray(a, a + n), offset + done);
      done += n;
      this.ahead(i);
    }
    return done;
  }
}
let inMemory = 0;
async function mountFile(file, path) {
  if (file.size <= IN_MEMORY_LIMIT && inMemory + file.size <= IN_MEMORY_TOTAL) {
    inMemory += file.size;
    FS.writeFile(path, new Uint8Array(await file.arrayBuffer()));
  } else {
    FS.writeFile(path, new Uint8Array(0));
    const node = FS.lookupPath(path).node, source = new ChunkedFile(file), base = node.stream_ops;
    node.usedBytes = file.size;
    node.mode &= ~0o222;
    node.stream_ops = { ...base, read(s, buf, off, len, pos) { try { return source.read(buf, off, len, pos); } catch (e) { console.warn(`Reading ${path}:`, e); throw new FS.ErrnoError(29 /* EIO */); } },
      write() { throw new FS.ErrnoError(69); }, mmap() { throw new FS.ErrnoError(43); } };
  }
  const t = file.lastModified || Date.now();
  FS.utime(path, t, t);
  stored.set(path, stamp(path));
}
// Files in ~/Media are stored in IndexedDB as File objects, including those written by Kdenlive (transcoded, stabilised or extracted clips).
const stored = new Map(), seen = new Map();
const stamp = path => { const s = FS.stat(path); return `${s.size}:${+s.mtime}`; };
const walk = d => FS.readdir(d).flatMap(n => { if (n === '.' || n === '..') return []; const p = `${d}/${n}`, m = FS.lstat(p).mode; return FS.isDir(m) ? walk(p) : FS.isFile(m) ? [p] : []; });
const notKept = (path, e) => { console.warn(`${path} will not survive a reload:`, e); toast('The browser could not store a clip. It will be missing after a reload.'); };
function keepMedia() {
  const now = new Set(walk(MEDIA));
  for (const p of now) {
    const s = stamp(p);
    if (stored.get(p) === s) continue;
    if (seen.get(p) !== s) { seen.set(p, s); continue; } // may still be written; checked again on the next pass
    stored.set(p, s);
    tx('readwrite', o => o.put(new File([FS.readFile(p)], p.slice(p.lastIndexOf('/') + 1), { lastModified: +FS.stat(p).mtime }), p)).catch(e => notKept(p, e));
  }
  for (const p of stored.keys()) if (!now.has(p)) { stored.delete(p); tx('readwrite', o => o.delete(p)).catch(() => {}); }
}
const db = new Promise((res, rej) => {
  const r = indexedDB.open('kdenlive-media', 1);
  r.onupgradeneeded = () => r.result.createObjectStore('files');
  r.onsuccess = () => res(r.result); r.onerror = () => rej(r.error);
});
db.catch(() => {});
const tx = async (mode, fn) => { const s = (await db).transaction('files', mode).objectStore('files'); return new Promise((res, rej) => { const r = fn(s); r.onsuccess = () => res(r.result); r.onerror = () => rej(r.error); }); };

async function importFiles(files) {
  const paths = [];
  toast(`Importing ${files.length} file${files.length > 1 ? 's' : ''}…`, true);
  for (const f of files) {
    const project = /\.(kdenlive|mlt|kdenlivetitle)$/i.test(f.name), dir = project ? HOME + '/Videos' : MEDIA;
    let path = `${dir}/${f.name.replace(/[\/\n]/g, '_')}`;
    if (FS.analyzePath(path).exists && stamp(path) !== `${f.size}:${f.lastModified}`) {
      const dot = path.lastIndexOf('.') > path.lastIndexOf('/') + 1 ? path.lastIndexOf('.') : path.length; let n = 1, p;
      do p = `${path.slice(0, dot)}-${n++}${path.slice(dot)}`; while (FS.analyzePath(p).exists);
      path = p;
    }
    if (!FS.analyzePath(path).exists) {
      try { await mountFile(f, path); } catch (e) { console.error(e); toast(`Could not read ${f.name}`); continue; }
      if (!project) tx('readwrite', s => s.put(f, path)).catch(e => notKept(path, e));
    }
    paths.push(path);
  }
  toast('');
  if (paths.some(p => p.startsWith(HOME + '/Videos'))) persist();
  return paths;
}

/* ---------- projects and settings ---------- */
let saving = false, again = false;
const watched = new Map();
function skipGrowingFiles(idbfs) { // excludes large files that changed since the last pass, such as a render in progress
  const all = idbfs.getLocalSet;
  idbfs.getLocalSet = (mount, done) => all(mount, (err, set) => {
    if (!err) for (const p of Object.keys(set.entries)) {
      const s = FS.lstat(p);
      if (!FS.isFile(s.mode) || s.size < 8 * CHUNK) continue;
      if (watched.get(p) !== stamp(p)) { watched.set(p, stamp(p)); delete set.entries[p]; }
    }
    done(err, set);
  });
}
function persist() {
  if (!FS) return;
  if (saving) { again = true; return; }
  saving = true;
  FS.syncfs(false, err => { saving = false; if (err) console.warn('Saving to browser storage failed:', err); if (again) { again = false; persist(); } });
}

/* ---------- user interface of the page ---------- */
let toastTimer;
function toast(text, sticky) { const t = $('toast'); clearTimeout(toastTimer); t.textContent = text; t.hidden = !text; if (text && !sticky) toastTimer = setTimeout(() => t.hidden = true, 6000); }
function progress(label, fraction) { $('step').textContent = label; $('bar').style.width = `${Math.round(fraction * 100)}%`; }
function fail(title, detail) { $('splash').hidden = false; $('splash').classList.add('failed'); $('step').textContent = title; $('detail').textContent = detail || ''; }

function download(path) {
  let blob;
  try {
    const node = FS.lookupPath(path, { follow: true }).node;
    try { blob = new Blob([node.contents.subarray(0, node.usedBytes)]); } catch { blob = new Blob([FS.readFile(path)]); } // the first variant avoids a copy in memory
  } catch (e) { console.warn(e); toast('That file no longer exists.'); return; }
  const a = document.createElement('a'), name = path.slice(path.lastIndexOf('/') + 1);
  a.href = URL.createObjectURL(blob); a.download = name; a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 60000);
  toast(`Downloading ${name}`);
}

/* ---------- loading ---------- */
async function fetchPacked(url, label, from, to, type) {
  const r = await fetch(url);
  if (!r.ok) throw new Error(`${url}: HTTP ${r.status}`);
  const total = +r.headers.get('content-length') || 0; let got = 0;
  const counted = r.body.pipeThrough(new TransformStream({ transform(c, ctl) { got += c.length; if (total) progress(label, from + (to - from) * got / total); ctl.enqueue(c); } }));
  return new Response(counted.pipeThrough(new DecompressionStream('gzip')), { headers: { 'content-type': type } });
}
function unpack(buffer) { // [u32 index length][json index][file data]
  const n = new DataView(buffer).getUint32(0, true), index = JSON.parse(new TextDecoder().decode(new Uint8Array(buffer, 4, n)));
  for (const d of index.dirs) FS.mkdirTree(d);
  for (const [path, offset, size, mode] of index.files) { FS.writeFile(path, new Uint8Array(buffer, 4 + n + offset, size), { canOwn: true }); if (mode) FS.chmod(path, mode); }
}
async function start() {
  if (!crossOriginIsolated) return fail('This page needs cross-origin isolation', 'Kdenlive uses threads, which browsers only allow when the server sends the COOP and COEP headers. Start the bundled serve.py, or see README.md for hosting.');
  if (typeof WebAssembly.Suspending !== 'function') return fail('This browser is not supported yet', 'Kdenlive needs JavaScript Promise Integration (JSPI). Use Chrome or Edge 137 or later.');
  // Two instances would overwrite each other's data in the browser storage
  const mine = await new Promise(res => navigator.locks.request('kdenlive', { ifAvailable: true }, lock => { res(!!lock); return lock ? new Promise(() => {}) : undefined; }));
  if (!mine) return fail('Kdenlive is already open in another tab', 'Close the other tab, then reload this page.');
  try {
    const dataReady = fetchPacked('kdenlive.data.gz', 'Loading effects and data', 0.65, 0.8, 'application/octet-stream').then(r => r.arrayBuffer());
    const module = await WebAssembly.compileStreaming(await fetchPacked('kdenlive.wasm.gz', 'Loading Kdenlive', 0, 0.65, 'application/wasm'));
    const data = await dataReady;
    progress('Starting', 0.9);
    const args = new URLSearchParams(location.search).getAll('arg');
    Module = await qtLoad({
      arguments: args,
      print: t => console.log(t), printErr: t => console.warn(t),
      kdenlivePickFiles(id, accept, multiple) {
        const i = document.createElement('input'); i.type = 'file'; i.accept = accept; i.multiple = multiple; i.hidden = true;
        document.body.append(i); // a detached element may be collected while the picker is open
        const answer = paths => { i.remove(); Module.kdenliveCall('kdenlive_files_picked', id, paths.join('\n')); };
        i.oncancel = () => answer([]);
        i.onchange = async () => answer(await importFiles([...i.files]));
        i.click();
      },
      kdeNotify(title, text) { toast(text || title); if (document.hidden && window.Notification?.permission === 'granted') new Notification(title, { body: text, icon: 'kdenlive.svg' }); },
      kdenliveDownload: download, kdenlivePersist() { persist(); setTimeout(persist, 1500); },
      kdenliveRestart() { persist(); setTimeout(() => location.reload(), 1500); },
      kdenliveReady() { document.documentElement.dataset.ready = '1'; },
      preRun: [m => {
        Module = m; FS = m.FS;
        unpack(data);
        for (const d of [MEDIA, ...PERSISTED]) FS.mkdirTree(d);
        const idbfs = m.IDBFS || FS.filesystems.IDBFS;
        skipGrowingFiles(idbfs);
        for (const d of PERSISTED) FS.mount(idbfs, {}, d);
        m.addRunDependency('storage');
        FS.syncfs(true, async err => {
          if (err) console.warn('Could not read browser storage:', err);
          try { const keys = await tx('readonly', s => s.getAllKeys()); for (const k of keys) await mountFile(await tx('readonly', s => s.get(k)), k); } catch (e) { console.warn('Stored media unavailable:', e); }
          // remove project locks of a previous session
          const unlock = d => { for (const n of FS.readdir(d)) { if (n[0] === '.' && n.length < 3) continue; const p = `${d}/${n}`; if (FS.isDir(FS.lstat(p).mode)) unlock(p); else if (n.endsWith('.kdenlive.lock')) FS.unlink(p); } };
          for (const d of [HOME + '/Videos', HOME + '/Documents']) unlock(d);
          m.removeRunDependency('storage');
        });
      }],
      qt: { module: Promise.resolve(module), entryFunction: window.kdenlive_entry, containerElements: [$('screen')], onLoaded: () => { $('splash').hidden = true; document.documentElement.dataset.loaded = '1'; },
        onExit: e => { persist(); fail(e.crashed ? 'Kdenlive stopped unexpectedly' : 'Kdenlive was closed', e.crashed ? (e.text || '') + ' Your last saved project is still in the browser. Reload to continue.' : 'Reload the page to start it again.'); } },
    });
    setInterval(() => { persist(); try { keepMedia(); } catch (e) { console.warn(e); } }, 5000); // only changed files are written
  } catch (e) { console.error(e); fail('Kdenlive could not start', String(e)); }
}

/* Drag and drop leaves the keyboard focus on the document body. Return it to the previously focused window. */
let focused = []; // most recent first; includes the window of the drag image, which does not accept the focus
addEventListener('focusin', e => { const t = e.composedPath()[0]; if (t.classList?.contains('qt-window-focus-helper')) focused = [t, ...focused.filter(x => x !== t && x.isConnected)]; }, true);
const refocus = () => {
  if (document.activeElement !== document.body) return null;
  return focused.filter(t => t.isConnected).find(t => { t.focus({ preventScroll: true }); return t.getRootNode().activeElement === t; });
};
for (const t of ['dragend', 'drop', 'pointerup']) addEventListener(t, () => { setTimeout(refocus, 0); setTimeout(refocus, 250); }, true);
addEventListener('keydown', e => { if (e.isTrusted && document.activeElement === document.body) refocus()?.dispatchEvent(new KeyboardEvent('keydown', e)); }, true);

/* Files dropped from the desktop. Qt handles drags that start inside the application. */
const external = e => e.dataTransfer && [...e.dataTransfer.types].includes('Files');
for (const t of ['dragenter', 'dragover', 'dragleave', 'drop']) addEventListener(t, async e => {
  if (!external(e)) return;
  e.preventDefault(); e.stopImmediatePropagation();
  $('drop').hidden = t === 'dragleave' ? e.relatedTarget !== null : t === 'drop';
  if (t === 'drop' && Module?.kdenliveCall) { const p = await importFiles([...e.dataTransfer.files]); if (p.length) Module.kdenliveCall('kdenlive_files_dropped', null, p.join('\n')); }
}, true);
addEventListener('visibilitychange', () => { if (document.hidden) persist(); });
addEventListener('beforeunload', e => { if (Module?._kdenlive_has_unsaved_changes?.()) { e.preventDefault(); e.returnValue = ''; } });
start();
