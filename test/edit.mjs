// Drag and drop to the timeline, and playback. Exports edit() and drag().
import { boot } from './start.mjs'; import { addClips } from './import.mjs';
export const drag = async ({ page, wait }, x0, y0, x1, y1) => {
  await page.mouse.move(x0, y0); await page.mouse.down(); await wait(150);
  for (let i = 1; i <= 14; i++) { await page.mouse.move(x0 + (x1 - x0) * i / 14, y0 + (y1 - y0) * i / 14); await wait(70); }
  await wait(400); await page.mouse.up(); await wait(2500);
};
export const edit = async c => {
  await boot(c); await addClips(c, ['pattern.mp4', 'fractal.mp4']); await c.page.mouse.click(365, 387); await c.wait(5000);
  await c.shot('switched');
};
export default async c => {
  await edit(c);
  await drag(c, 150, 250, 180, 690); await c.shot('dropped');
  await drag(c, 150, 197, 480, 690); await c.shot('dropped2');
  await c.page.mouse.click(1242, 389); await c.wait(3000); await c.shot('play1'); await c.wait(2000); await c.shot('play2'); await c.page.mouse.click(1242, 389); await c.wait(1000);
};
