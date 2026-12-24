// Import and storage logic of kdenlive-page.js: name collisions, missing files, growing files, cancelled picker.
import { boot } from './start.mjs';
export default async c => {
  const { page, wait, log } = c; await boot(c); const ok = (name, v) => log.push(`CHECK ${v ? 'ok  ' : 'FAIL'} ${name}`);
  const r = await page.evaluate(async () => {
    const out = {}, F = (n, fill, t) => new File([new Uint8Array(1000).fill(fill)], n, { lastModified: t }), read = p => Module.FS.readFile(p)[0];
    const a = await importFiles([F('same.bin', 1, 1000)]), b = await importFiles([F('same.bin', 2, 2000)]), again = await importFiles([F('same.bin', 1, 1000)]);
    out.same = [a[0], b[0], again[0], read(a[0]), read(b[0])];
    const n1 = await importFiles([F('noextension', 3, 1)]), n2 = await importFiles([F('noextension', 4, 2)]); out.noext = [n1[0], n2[0]];
    const big = F('gone.bin', 5, 5); Object.defineProperty(big, 'size', { value: 9e9 }); big.slice = () => new Blob([]); const g = await importFiles([big]);
    const x = XMLHttpRequest.prototype.send; XMLHttpRequest.prototype.send = () => { throw new DOMException('gone', 'NetworkError'); };
    try { const s = Module.FS.open(g[0], 'r'); Module.FS.read(s, new Uint8Array(10), 0, 10, 0); out.gone = 'no error'; } catch (e) { out.gone = [e.name, e.errno]; } XMLHttpRequest.prototype.send = x; Module.FS.unlink(g[0]);
    const V = '/home/web_user/Videos/', inDb = async p => new Promise(r => { const q = indexedDB.open('/home/web_user/Videos'); q.onsuccess = () => { const g = q.result.transaction('FILE_DATA').objectStore('FILE_DATA').get(p); g.onsuccess = () => { q.result.close(); r(g.result?.contents?.length || 0); }; }; });
    const pause = ms => new Promise(r => setTimeout(r, ms));
    for (let i = 1; i <= 4; i++) { Module.FS.writeFile(V + 'render.bin', new Uint8Array(9e6 + i)); persist(); await pause(700); } out.growing = await inDb(V + 'render.bin');
    persist(); await pause(1500); out.finished = await inDb(V + 'render.bin'); Module.FS.unlink(V + 'render.bin'); return out;
  });
  log.push('RESULT ' + JSON.stringify(r));
  ok('same name and size, other file', r.same[0] !== r.same[1] && r.same[0] === r.same[2] && r.same[3] === 1 && r.same[4] === 2); ok('no extension', r.noext[1].endsWith('/noextension-1')); ok('vanished file gives an I/O error', r.gone[1] === 29);
  ok('a growing file is not stored', r.growing === 0); ok('a finished file is', r.finished === 9000004);
  const cancel = await page.evaluate(() => { const old = HTMLInputElement.prototype.click; let i; HTMLInputElement.prototype.click = function () { i = this; }; const k = Module.kdenliveCall; let got; Module.kdenliveCall = (...a) => { got = a; k(...a); }; Module.kdenlivePickFiles(12345, '*', false); i.oncancel(); HTMLInputElement.prototype.click = old; Module.kdenliveCall = k; return got; });
  ok('a cancelled picker answers', cancel?.[0] === 'kdenlive_files_picked' && cancel[2] === ''); await wait(1000); ok('still alive', await page.evaluate(() => 1) === 1);
};
