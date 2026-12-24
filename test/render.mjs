// Rendering to MP4 and download of the result.
import { edit, drag } from './edit.mjs'; import fs from 'fs';
export default async c => {
  await edit(c); await drag(c, 150, 250, 180, 690);
  c.page.on('download', async d => { const p = new URL('./out/' + d.suggestedFilename(), import.meta.url).pathname; await d.saveAs(p); c.log.push(`[${c.stamp()}] DOWNLOADED ${d.suggestedFilename()} ${fs.statSync(p).size} bytes`); });
  await c.page.mouse.click(675, 57); await c.wait(6000); await c.shot('render1');
  if (c.page.renderAt) return;
  const [x, y] = (process.env.CLICK || '0,0').split(',').map(Number);
  if (x) { await c.page.mouse.click(x, y); for (let i = 0; i < 24; i++) { await c.wait(5000); if (i === 2) await c.shot('render2'); if (c.log.some(l => /DOWNLOADED/.test(l))) break; } await c.wait(1500); await c.shot('render3'); }
};
