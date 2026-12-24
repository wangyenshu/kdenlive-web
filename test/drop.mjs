// Dropping a file on the window and, with BIG=<path>, importing a file above the in-memory limit.
import { boot } from './start.mjs'; import { addClips } from './import.mjs'; import fs from 'fs';
export default async c => {
  const { page, wait, shot, log } = c; await boot(c);
  const b64 = fs.readFileSync(new URL('./media/still.png', import.meta.url)).toString('base64');
  await page.evaluate(b => { const dt = new DataTransfer(); dt.items.add(new File([Uint8Array.from(atob(b), x => x.charCodeAt(0))], 'dropped.png', { type: 'image/png' }));
    for (const t of ['dragenter', 'dragover', 'drop']) document.querySelector('#screen').dispatchEvent(new DragEvent(t, { bubbles: true, composed: true, cancelable: true, dataTransfer: dt, clientX: 200, clientY: 250 })); }, b64);
  await wait(6000); await shot('drop1');
  if (process.env.BIG) { await addClips(c, [process.env.BIG]); await wait(12000); await shot('drop2'); log.push('HEAP ' + await page.evaluate(() => Math.round(Module.HEAPU8?.length / 1048576) + ' MB, media ' + JSON.stringify(Module.FS.readdir('/home/web_user/Media').slice(2).map(n => [n, Module.FS.stat('/home/web_user/Media/' + n).size, Module.FS.lookupPath('/home/web_user/Media/' + n).node.contents?.length])))); }
};
