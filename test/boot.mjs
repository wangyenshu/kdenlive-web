// Screenshot of the loading page after nine seconds.
export default async ({ page, shot, wait }) => { await wait(9000); await shot('boot1'); };
