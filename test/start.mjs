// Start-up to the main window. Exports boot() for the other scenarios.
export const boot = async ({ page, wait, log, stamp, shot }) => {
  await wait(4000); await page.mouse.click(297, 898); await wait(1000);
  for (let i = 0; i < 60; i++) { if (await page.evaluate(() => document.documentElement.dataset.ready)) { log.push(`[${stamp()}] MAIN WINDOW READY`); break; } await wait(1000); }
  await wait(5000);
};
export default async c => { await boot(c); await c.shot('main1'); };
