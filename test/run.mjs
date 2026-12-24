// Test runner. Usage: node run.mjs <scenario.mjs>. See docs/TESTING.md for the environment variables.
import { createRequire } from 'module'; import { spawn } from 'child_process'; import path from 'path'; import fs from 'fs';
const { chromium } = createRequire(import.meta.url)('playwright');
const here = path.dirname(new URL(import.meta.url).pathname), port = 8100 + Math.floor(Math.random() * 500);
const server = spawn('python3', [path.join(here, '../dist/serve.py'), String(port)], { stdio: 'ignore' });
await new Promise(r => setTimeout(r, 800));
const browser = await chromium.launch({ executablePath: process.env.CHROME || '/usr/bin/google-chrome', headless: true, args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required', ...(process.env.DEBUGPORT ? ['--remote-debugging-port=' + process.env.DEBUGPORT] : [])] });
const page = await browser.newPage({ viewport: { width: 1600, height: 950 }, acceptDownloads: true });
const log = []; const t0 = Date.now(); const stamp = () => ((Date.now() - t0) / 1000).toFixed(1);
page.on('console', m => log.push(`[${stamp()}] ${m.type()}: ${m.text()}`)); page.on('pageerror', e => log.push(`[${stamp()}] PAGEERROR ${e.message}\n${(e.stack || '').split('\n').slice(0, 14).join('\n')}`));
page.on('filechooser', () => {});
page.on('crash', () => log.push(`[${stamp()}] CRASH`));
const shot = async n => { try { await page.screenshot({ path: path.join(here, 'shots', n + '.png'), timeout: 60000 }); } catch (e) { log.push('shot failed ' + n + ' ' + e.message.split('\n')[0]); } };
// Watchdog: if the page stops responding, pause it in the debugger and record the main thread's stack.
let hung = false; const cdp = await page.context().newCDPSession(page); await cdp.send('Debugger.enable', { maxScriptsCacheSize: 1e6 }).catch(() => {});
const dump = async why => { hung = true; const got = new Promise(r => cdp.once('Debugger.paused', r)); await cdp.send('Debugger.pause'); const p = await Promise.race([got, new Promise(r => setTimeout(r, 8000))]);
  const pool = await cdp.send('Runtime.evaluate', { expression: '(P => P ? `threads: ${P.runningWorkers.length} running, ${P.unusedWorkers.length} spare` : `?`)(Module.wasmThreads)' }).catch(e => ({ result: { value: e.message } }));
  log.push(`[${stamp()}] ${pool.result.value}`); log.push(`[${stamp()}] HANG (${why}) main thread:\n` + (p ? p.callFrames.slice(0, 45).map(f => '    ' + (f.functionName || '?')).join('\n') : '    could not pause')); fs.writeFileSync(path.join(here, 'console.log'), log.join('\n')); if (p) await cdp.send('Debugger.resume'); };
const watchdog = async () => { while (!hung) { await new Promise(r => setTimeout(r, 3000)); const ok = await Promise.race([page.evaluate(() => 1).catch(() => 1), new Promise(r => setTimeout(() => r(0), +(process.env.HANG || 15000)))]); if (!ok && !hung) { await dump('no answer for 15 s'); fs.writeFileSync(path.join(here, 'console.log'), log.join('\n')); await browser.close().catch(() => {}); server.kill(); process.exit(2); } } };
const wait = ms => new Promise(r => setTimeout(r, ms));
try {
  watchdog(); await page.goto(`http://localhost:${port}/` + (process.env.QUERY || ''));
  const limit = +(process.env.LIMIT || 150);
  for (let i = 0; i < limit; i++) { await wait(1000); const s = await page.evaluate(() => [document.documentElement.dataset.ready, document.querySelector('#splash')?.className, document.querySelector('#step')?.textContent]).catch(() => []); if (s[0] || (process.env.WAITFOR === 'loaded' && await page.evaluate(() => document.documentElement.dataset.loaded)) || s[1] === 'failed') { log.push(`[${stamp()}] STATE ${s}`); break; } }
  if (process.argv[2]) { const m = await import(path.resolve(process.argv[2])); await m.default({ page, shot, wait, log, stamp, browser }); } else { await wait(4000); await shot('start'); }
} catch (e) { log.push('SCENARIO ' + e.stack); await shot('error'); }
fs.writeFileSync(path.join(here, 'console.log'), log.join('\n')); await Promise.race([browser.close(), wait(5000)]); server.kill(); process.exit(0);
