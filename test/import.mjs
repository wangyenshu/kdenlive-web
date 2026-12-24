// Import of video, audio and image files through the file picker. Exports addClips().
import { boot } from './start.mjs';
export const addClips = async ({ page, wait, log }, files) => {
  await page.evaluate(() => { const f = Module.kdenlivePickFiles; Module.kdenlivePickFiles = (...a) => { console.log('PICK ' + JSON.stringify(a)); f(...a); }; }).catch(e => log.push('EVAL ' + e.message));
  const chooser = page.waitForEvent('filechooser', { timeout: 15000 });
  await page.mouse.click(20, 101);
  await (await chooser).setFiles(files.map(f => new URL('./media/' + f, import.meta.url).pathname));
  await wait(12000);
};
export default async c => { await boot(c); await c.shot('main2'); await addClips(c, ['pattern.mp4', 'fractal.mp4', 'tone.mp3', 'still.png']); await c.shot('import'); };
