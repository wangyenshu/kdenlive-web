// Runs a list of actions, e.g. STEPS='click 495,15; wait 800; shot menu; key Escape'. See docs/TESTING.md.
import fs from 'fs';
import { edit, drag } from './edit.mjs';
export default async c => {
  const { page, wait, shot, log, stamp } = c; await wait(3000);
  page.on('download', async d => { const p = new URL('./out/' + d.suggestedFilename(), import.meta.url).pathname; await d.saveAs(p); log.push(`[${stamp()}] DOWNLOADED ${d.suggestedFilename()}`); });
  if (process.env.PRE === 'edit') { await edit(c); await drag(c, 150, 250, 180, 690); await wait(3000); }
  for (const s of (process.env.STEPS || '').split(';').map(x => x.trim()).filter(Boolean)) {
    const [op, ...r] = s.split(' '), a = r.join(' '), [x, y] = a.split(',').map(Number); log.push(`[${stamp()}] STEP ${s}`);
    if (op === 'click') await page.mouse.click(x, y); else if (op === 'dbl') await page.mouse.dblclick(x, y); else if (op === 'right') await page.mouse.click(x, y, { button: 'right' });
    else if (op === 'wait') await wait(+a); else if (op === 'shot') await shot(a); else if (op === 'key') await page.keyboard.press(a); else if (op === 'type') await page.keyboard.type(a, { delay: 80 });
    else if (op === 'ls') log.push('LS ' + a + ' ' + await page.evaluate(d => { const F = Module.FS || window.FS || kdenlive?.FS; return F ? JSON.stringify(F.readdir(d).filter(n => n[0] !== '.').map(n => [n, F.stat(d + '/' + n).size])) + ' pool ' + (P => P ? P.runningWorkers.length + '/' + P.unusedWorkers.length : '?')(Module.wasmThreads) : 'no FS'; }, a).catch(e => e.message.split('\n')[0]));
    else if (op === 'until') { const t0 = Date.now(); while (!log.some(l => l.includes(a) && !/STEP|TOOK/.test(l)) && Date.now() - t0 < 200000) await wait(200); log.push(`TOOK ${((Date.now() - t0) / 1000).toFixed(1)} s until ${a}`); }
    else if (op === 'js') log.push('JS ' + await page.evaluate(a).catch(e => e.message));
    else if (op === 'cpu') { // CPU time used by the worker threads during the given interval
      const used = () => { const t = {}; for (const d of fs.readdirSync('/proc').filter(d => /^\d+$/.test(d))) try { for (const k of fs.readdirSync(`/proc/${d}/task`)) { const f = fs.readFileSync(`/proc/${d}/task/${k}/stat`, 'utf8'), i = f.lastIndexOf(')'), v = f.slice(i + 2).split(' '); if (/Dedicated/.test(f.slice(0, i))) t[k] = +v[11] + +v[12]; } } catch {} return t; };
      const a0 = used(); await wait(+a); const a1 = used(), d = Object.keys(a1).map(k => a1[k] - (a0[k] || 0)); log.push(`WORKERS used ${(d.reduce((x, y) => x + y, 0) / 100).toFixed(2)} s in ${+a / 1000} s, ${d.filter(x => x > 5).length} of ${d.length} busy`);
    } else if (op === 'reload') { page.once('dialog', d => d.accept()); await page.reload(); await page.waitForFunction(() => document.documentElement.dataset.loaded, null, { timeout: 120000 }); await wait(6000); }
    else if (op === 'drag') { const [q, w, e, r2] = a.split(',').map(Number); await drag(c, q, w, e, r2); }
    await wait(400);
  }
};
