// Hosting without COOP and COEP headers: coi.js has to provide them.
import { createRequire } from 'module'; import { spawn } from 'child_process';
const { chromium } = createRequire(import.meta.url)('playwright');
const s = spawn('python3', ['-m', 'http.server', '8777', '--bind', '127.0.0.1', '--directory', new URL('../dist', import.meta.url).pathname], { stdio: 'ignore' }); await new Promise(r => setTimeout(r, 1000));
const b = await chromium.launch({ executablePath: process.env.CHROME || '/usr/bin/google-chrome', args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] }); const p = await b.newPage();
await p.goto('http://localhost:8777/'); let r; for (let i = 0; i < 40; i++) { await new Promise(x => setTimeout(x, 1000)); r = await p.evaluate(() => [crossOriginIsolated, document.documentElement.dataset.loaded, document.querySelector('#step').textContent]).catch(() => null); if (r?.[1]) break; }
console.log('plain host:', JSON.stringify(r)); await b.close(); s.kill(); process.exit(0);
