#!/usr/bin/env node
// QA step Q6: two exported web builds, each launched straight into the
// late-game benchmark fight (--bench=late) in Chromium with the CPU throttled
// 4x (about a cheap phone), measured alternately; prints and writes our code's
// ms per frame (sim / view / HUD, from the BENCH line) and draw calls.
// Swiftshader sets the fps here, so read our code's ms, not the fps.
//   node tools/qa/web_perf.js BASE_DIR CUR_DIR [--rounds 2] [--json OUT]
// Called by tools/qa/perf_guard.py --web.
'use strict';
const { chromium } = require('playwright');
const http = require('http');
const fs = require('fs');
const path = require('path');

const argv = process.argv.slice(2);
const arg = (k, d) => { const i = argv.indexOf(k); return i >= 0 ? argv[i + 1] : d; };
const DIRS = { base: argv[0], cur: argv[1] };
const ROUNDS = parseInt(arg('--rounds', '2'), 10);
const OUT = arg('--json', '');
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.png': 'image/png' };

function serve(dir) {
  const root = path.resolve(dir);
  return new Promise((res) => {
    const srv = http.createServer((req, rsp) => {
      const p = path.join(root, decodeURIComponent(req.url.split('?')[0]));
      if (!p.startsWith(root) || !fs.existsSync(p) || fs.statSync(p).isDirectory()) { rsp.writeHead(404); rsp.end(); return; }
      let body = fs.readFileSync(p);
      if (p.endsWith('index.html')) body = Buffer.from(body.toString().replace('"args":[]', '"args":["--bench=late"]'));
      rsp.writeHead(200, { 'Content-Type': TYPES[path.extname(p)] || 'application/octet-stream', 'Cache-Control': 'no-store' });
      rsp.end(body);
    });
    srv.listen(0, '127.0.0.1', () => res(srv));
  });
}

async function measure(browser, url) {
  const page = await (await browser.newContext({ viewport: { width: 1280, height: 720 } })).newPage();
  let line = '';
  page.on('console', (m) => { if (m.text().startsWith('BENCH v')) line = m.text(); });
  await page.route('https://sdk.crazygames.com/**', (r) => r.fulfill({ status: 200, contentType: 'text/javascript',
    body: "window.CrazyGames={SDK:{environment:'disabled',init:function(){return Promise.reject()}}};" }));
  const cdp = await page.context().newCDPSession(page);
  await page.goto(url);
  await page.waitForTimeout(3000);
  await cdp.send('Emulation.setCPUThrottlingRate', { rate: 4 });
  const t = Date.now() + 15 * 60000;
  while (!line && Date.now() < t) await page.waitForTimeout(1000);
  await page.context().close();
  if (!line) throw new Error('no BENCH line from ' + url);
  const m = line.match(/sim ([\d.]+) view ([\d.]+) hud ([\d.]+) ms \| dc (\d+)/);
  return { sim: +m[1], view: +m[2], hud: +m[3], total: +m[1] + +m[2] + +m[3], dc: +m[4], line };
}

(async () => {
  const srv = { base: await serve(DIRS.base), cur: await serve(DIRS.cur) };
  const url = (k) => `http://127.0.0.1:${srv[k].address().port}/index.html`;
  const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });
  const runs = { base: [], cur: [] };
  for (let i = 0; i < ROUNDS; i++) {
    for (const k of ['base', 'cur']) {
      const r = await measure(browser, url(k));
      console.log(`  web ${k} round ${i + 1}: ${r.line.split('|').slice(1, 3).join('|').trim()}`);
      runs[k].push(r);
    }
  }
  await browser.close();
  const best = (rs) => ({ sim: Math.min(...rs.map((r) => r.sim)), view: Math.min(...rs.map((r) => r.view)),
    hud: Math.min(...rs.map((r) => r.hud)), total: Math.min(...rs.map((r) => r.total)),
    dc: rs.reduce((s, r) => s + r.dc, 0) / rs.length });
  const out = { base: best(runs.base), cur: best(runs.cur) };
  if (OUT) fs.writeFileSync(OUT, JSON.stringify(out, null, 1));
  srv.base.close(); srv.cur.close();
})().catch((e) => { console.error(e); process.exit(1); });
