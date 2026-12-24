// Keyboard focus after drag and drop (diagnostic output in the log).
import { edit, drag } from './edit.mjs';
export default async c => {
  const { page, wait, log } = c;
  const info = tag => page.evaluate(tag => { const all = []; const walk = r => { for (const e of r.querySelectorAll('*')) { if (e.classList?.contains('qt-window-focus-helper')) all.push(e); if (e.shadowRoot) walk(e.shadowRoot); } }; walk(document);
    let deep = document.activeElement; while (deep?.shadowRoot?.activeElement) deep = deep.shadowRoot.activeElement;
    const out = { tag, active: deep?.className || deep?.tagName, last: typeof lastFocus === 'undefined' ? 'undef' : lastFocus && { connected: lastFocus.isConnected, idx: all.indexOf(lastFocus) }, helpers: all.map(e => ({ tab: e.tabIndex, inert: !!e.closest('[inert]'), disp: getComputedStyle(e).display, vis: getComputedStyle(e).visibility })) };
    if (tag === 'try') { const r = []; for (const e of all) { e.focus({ preventScroll: true }); let d = document.activeElement; while (d?.shadowRoot?.activeElement) d = d.shadowRoot.activeElement; r.push(d === e); } out.focusable = r; } return JSON.stringify(out); }, tag).then(s => log.push('INFO ' + s));
  await page.evaluate(() => { for (const t of ['focusin', 'focusout', 'dragstart', 'dragend', 'drop', 'pointerup', 'blur']) addEventListener(t, e => console.log('EV ' + t + ' ' + (e.composedPath()[0]?.className || e.composedPath()[0]?.tagName || 'window')), true); });
  await edit(c); await info('before'); await drag(c, 150, 250, 180, 690); await info('after'); await info('try'); await wait(1000); await info('end');
};
