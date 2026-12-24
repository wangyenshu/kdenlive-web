// Ctrl+S after drag and drop.
import { edit, drag } from './edit.mjs';
export default async c => {
  const { page, wait, shot, log } = c; await edit(c); await drag(c, 150, 250, 180, 690);
  await page.evaluate(() => addEventListener('keydown', e => console.log('KEY ' + e.key + ' ctrl=' + e.ctrlKey + ' target=' + e.target.tagName + ' prevented=' + e.defaultPrevented), true));
  await page.keyboard.press('Control+s'); await wait(4000); await shot('save1');
  await page.mouse.click(202, 57); await wait(5000); await shot('save2');
};
