// CPU profile of idle worker threads. Requires DEBUGPORT and a build linked with --profiling-funcs.
import fs from 'fs';
export default async ({ page, wait, log }) => {
  await wait(3000); await page.keyboard.press('Escape'); await wait(12000);
  const names = {}; const snap = () => { const t = {}; for (const d of fs.readdirSync('/proc').filter(d => /^\d+$/.test(d))) try { for (const k of fs.readdirSync(`/proc/${d}/task`)) { const f = fs.readFileSync(`/proc/${d}/task/${k}/stat`, 'utf8'), i = f.lastIndexOf(')'), v = f.slice(i + 2).split(' '); t[k] = +v[11] + +v[12]; names[k] = f.slice(f.indexOf('(') + 1, i) + '/' + d; } } catch {} return t; };
  const a = snap(); await wait(5000); const b = snap(); log.push('THREADS ' + Object.keys(b).map(k => [b[k] - (a[k] || 0), names[k]]).filter(x => x[0] > 10).sort((x, y) => y[0] - x[0]).slice(0, 14).map(x => x.join(' ')).join(', '));
  const v = await (await fetch(`http://127.0.0.1:${process.env.DEBUGPORT}/json/list`)).json(), ws = new WebSocket(v.find(t => t.type === 'page').webSocketDebuggerUrl), pending = new Map(), ids = []; let n = 0;
  await new Promise(r => ws.onopen = r);
  ws.onmessage = e => { const m = JSON.parse(e.data); if (m.method === 'Target.attachedToTarget' && m.params.targetInfo.type === 'worker') ids.push(m.params.sessionId); if (pending.has(m.id)) { pending.get(m.id)(m.result || m); pending.delete(m.id); } };
  const send = (sessionId, method, params = {}) => new Promise(r => { const id = ++n; pending.set(id, r); ws.send(JSON.stringify({ id, sessionId, method, params })); setTimeout(() => r({}), 15000); });
  await send(undefined, 'Target.setAutoAttach', { autoAttach: true, waitForDebuggerOnStart: false, flatten: true }); await wait(2000); log.push(`${ids.length} workers`);
  await Promise.all(ids.map(async s => { await send(s, 'Profiler.enable'); await send(s, 'Profiler.setSamplingInterval', { interval: 2000 }); }));
  await Promise.all(ids.map(s => send(s, 'Profiler.start'))); await wait(5000);
  const res = await Promise.all(ids.map(s => send(s, 'Profiler.stop')));
  log.push(`${res.filter(r => r.profile).length} profiles`);
  for (const r of res) {
    if (!r.profile) continue; const by = new Map(r.profile.nodes.map(x => [x.id, x])), parent = new Map(); for (const x of r.profile.nodes) for (const c of x.children || []) parent.set(c, x.id);
    const self = new Map(); r.profile.samples.forEach((id, i) => self.set(id, (self.get(id) || 0) + r.profile.timeDeltas[i])); const total = [...self.values()].reduce((a, b) => a + b, 0);
    const top = [...self].filter(([id]) => !/^\((idle|program|root)/.test(by.get(id).callFrame.functionName)).sort((a, b) => b[1] - a[1]); const busy = top.reduce((a, x) => a + x[1], 0);
    if (busy / total < 0.02) continue; log.push(`WORKER busy ${(100 * busy / total).toFixed(0)} %`);
    for (const [id, t] of top.slice(0, 3)) { const st = []; for (let k = id; k && st.length < 16; k = parent.get(k)) st.push(by.get(k).callFrame.functionName); log.push(`   ${(t / 1000).toFixed(0)} ms ${st.join(' < ')}`); }
  }
};
