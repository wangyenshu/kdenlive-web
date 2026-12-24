// Applying an effect to a timeline clip.
import { edit, drag } from './edit.mjs';
export default async c => {
  const { page, wait, shot, log } = c; await edit(c); await drag(c, 150, 250, 180, 690);
  await page.mouse.click(215, 690); await wait(1500); await page.mouse.click(223, 427); await wait(4000); await shot('fx1');
  await page.mouse.click(250, 137); await wait(800); await page.keyboard.type('sepia', { delay: 120 }); await wait(4000); await shot('fx2');
  if (process.env.FX) { const [x, y] = process.env.FX.split(',').map(Number); await page.mouse.dblclick(x, y); await wait(8000); await shot('fx3'); }
};
