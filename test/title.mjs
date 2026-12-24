// Title editor.
import { edit, drag } from './edit.mjs';
export default async c => {
  const { page, wait, shot } = c; await edit(c); await drag(c, 150, 250, 180, 690);
  await page.mouse.click(45, 101); await wait(2500); await page.mouse.click(90, 220); await wait(9000); await shot('title1');
  if (!process.env.STEP) return;
  await page.mouse.click(800, 420); await wait(1500); await page.keyboard.type('Hello from the browser', { delay: 90 }); await wait(2500); await shot('title2');
};
