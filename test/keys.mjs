// Keyboard shortcuts after drag and drop.
import { edit, drag } from './edit.mjs';
export default async c => {
  const { page, wait, shot, log } = c; await edit(c); await drag(c, 150, 250, 180, 690);
  const focus = () => page.evaluate(() => { let e = document.activeElement, s = []; while (e) { s.push(e.tagName + '.' + e.className); e = e.shadowRoot?.activeElement; } return s.join(' > '); });
  const windows = () => page.evaluate(() => { const n = []; const walk = r => { for (const e of r.querySelectorAll('*')) { if (e.classList?.contains('window-name')) n.push(e.textContent); if (e.shadowRoot) walk(e.shadowRoot); } }; walk(document); return n.join('|'); });
  for (let i = 0; i < 4; i++) {
    log.push(`TRY ${i} focus=${await focus()}`); await page.keyboard.press('Control+s'); await wait(7000); await shot('dlg'); const w = await windows(); log.push(`TRY ${i} windows=${w}`);
    if (/Save/.test(w)) { await page.keyboard.press('Escape'); await wait(2500); } await c.shot('keys' + i);
  }
};
