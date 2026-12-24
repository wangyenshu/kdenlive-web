// Saving a project, reloading the page and reopening the project.
import { edit, drag } from './edit.mjs';
export default async c => {
  const { page, wait, shot, log, stamp } = c;
  page.on('dialog', d => { log.push('DIALOG ' + d.type()); d.accept(); });
  await edit(c); await drag(c, 150, 250, 180, 690);
  await page.keyboard.press('Control+s'); await wait(9000);
  await page.mouse.click(785, 587); await wait(800); await page.keyboard.type('demo.kdenlive', { delay: 90 }); await wait(800); await shot('save1');
  await page.keyboard.press('Enter'); await wait(8000); await shot('save2');
  log.push('VIDEOS ' + JSON.stringify(await page.evaluate(() => Module.FS.readdir('/home/web_user/Videos')).catch(e => e.message)));
  await wait(3000); await page.reload(); log.push(`[${stamp()}] RELOADED`); await wait(12000); await shot('reload1');
  log.push('AFTER ' + JSON.stringify(await page.evaluate(() => ({ videos: Module.FS.readdir('/home/web_user/Videos'), media: Module.FS.readdir('/home/web_user/Media') })).catch(e => e.message)));
  if (process.env.REOPEN) { const [x, y] = process.env.REOPEN.split(',').map(Number); await page.mouse.click(x, y); await wait(25000); await shot('reload2'); }
};
