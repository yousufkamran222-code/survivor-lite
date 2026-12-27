#!/usr/bin/env node
// QA step Q5 (docs/QA_PLAN.md), the web build in Chromium.
//
// Serves an exported web build on 127.0.0.1, replaces the CrazyGames SDK with a
// recording fake (environment "local": gameplayStart/Stop and cloud saves are
// logged, a QA profile can be handed in as the cloud save), and checks:
//   1. slow load: on a throttled connection the loading screen shows at once
//      and the game still starts;
//   2. audio unlock: no audio runs before the first tap, it runs after it;
//   3. focus loss: the window losing focus mid-run pauses play (gameplayStop),
//      Backspace resumes (gameplayStart);
//   4. resize like fullscreen: the canvas follows the page at 1920x1080 and back;
//   5. memory over a long session: a keyboard monkey plays menus and runs for
//      --minutes; the wasm heap and the JS heap must level off.
// Usage (repo root, after tools/crazygames_build.sh):
//   node tools/qa/web_check.js [--build build/crazygames] [--minutes 8] [--out DIR]
// Exit 1 on any failure. Uses the pre-installed Playwright + Chromium.
'use strict';
const { chromium } = require('playwright');
const http = require('http');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { execFileSync } = require('child_process');

const arg = (k, d) => { const i = process.argv.indexOf(k); return i >= 0 ? process.argv[i + 1] : d; };
const BUILD = arg('--build', 'build/crazygames');
const MINUTES = parseFloat(arg('--minutes', '8'));
const OUT = arg('--out', '');

const FAKE_SDK = `
window.__cg = window.__cg || {calls: [], data: {}};
(function(){
  var log = function(k){ return function(){ window.__cg.calls.push([k, performance.now()]); }; };
  window.CrazyGames = {SDK: {
    environment: 'local',
    init: function(){ return Promise.resolve(); },
    game: {gameplayStart: log('start'), gameplayStop: log('stop'), happytime: log('happy'),
           loadingStart: log('loading_start'), loadingStop: log('loading_stop')},
    data: {
      getItem: function(k){ if (window.__cg.fail) { throw new Error('data module'); } return (k in window.__cg.data) ? window.__cg.data[k] : null; },
      setItem: function(k, v){ window.__cg.data[k] = String(v); window.__cg.calls.push(['save', performance.now()]); },
      removeItem: function(k){ delete window.__cg.data[k]; }, clear: function(){ window.__cg.data = {}; }
    },
    ad: {requestAd: function(t, cb){ if (cb && cb.adFinished) setTimeout(cb.adFinished, 50); }, hasAdblock: function(){ return Promise.resolve(false); }},
    user: {getUser: function(){ return Promise.resolve(null); }, isUserAccountAvailable: false}
  }};
})();
`;

// Before any page script: record audio contexts and the wasm memory.
const INIT = `
window.__ctx = [];
window.__cg = {calls: [], data: {}};
(function(){
  var AC = window.AudioContext || window.webkitAudioContext;
  if (AC) {
    var W = function(a, b){ var c = new AC(a, b); window.__ctx.push(c); return c; };
    W.prototype = AC.prototype;
    window.AudioContext = W; window.webkitAudioContext = W;
  }
  var grab = function(r){ try { var ex = (r.instance || r).exports;
    for (var k in ex) if (ex[k] instanceof WebAssembly.Memory) window.__wasmMem = ex[k]; } catch(e){} return r; };
  var i1 = WebAssembly.instantiate, i2 = WebAssembly.instantiateStreaming;
  WebAssembly.instantiate = function(){ return i1.apply(this, arguments).then(grab); };
  if (i2) WebAssembly.instantiateStreaming = function(){ return i2.apply(this, arguments).then(grab); };
})();
`;

const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.png': 'image/png', '.pck': 'application/octet-stream' };

function serve(dir) {
  return new Promise((res) => {
    const srv = http.createServer((req, rsp) => {
      const p = path.join(path.resolve(dir), decodeURIComponent(req.url.split('?')[0]));
      if (!p.startsWith(path.resolve(dir)) || !fs.existsSync(p) || fs.statSync(p).isDirectory()) { rsp.writeHead(404); rsp.end(); return; }
      rsp.writeHead(200, { 'Content-Type': TYPES[path.extname(p)] || 'application/octet-stream', 'Cache-Control': 'no-store' });
      fs.createReadStream(p).pipe(rsp);
    });
    srv.listen(0, '127.0.0.1', () => res(srv));
  });
}

function profileJson(kind) {
  const out = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'qa-')), 'p.json');
  execFileSync('godot', ['--headless', '--path', '.', '-s', 'res://tools/qa/profile_json.gd', '--', kind, out], { stdio: 'ignore' });
  return fs.readFileSync(out, 'utf8');
}

let fails = 0;
function result(name, probs, notes) {
  console.log(name.padEnd(44) + (probs.length ? ' FAIL' : ' ok'));
  for (const n of notes) console.log('    ' + n);
  for (const p of probs) console.log('    ' + p);
  if (probs.length) fails++;
}
async function shot(page, name) { if (OUT) await page.screenshot({ path: path.join(OUT, name + '.png') }); }
const calls = async (page, kind) => (await page.evaluate('window.__cg.calls')).filter((c) => !kind || c[0] === kind);
async function waitFor(page, js, s) {
  const t = Date.now() + s * 1000;
  while (Date.now() < t) { if (await page.evaluate(js)) return true; await page.waitForTimeout(250); }
  return false;
}

async function openGame(browser, url, profile, slow, errors, fail = false) {
  const page = await (await browser.newContext({ viewport: { width: 1280, height: 720 } })).newPage();
  page.on('pageerror', (e) => errors.push('page error: ' + e.message));
  page.on('console', (m) => { if (m.text().includes('SCRIPT ERROR')) errors.push('console: ' + m.text().split('\n')[0]); });
  let sdkRequests = 0;
  await page.route('https://sdk.crazygames.com/**', (r) => { sdkRequests++; r.fulfill({ status: 200, contentType: 'text/javascript', body: FAKE_SDK }); });
  await page.addInitScript(INIT + (profile ? `window.__cg.data['petri_profile'] = ${JSON.stringify(profile)};` : '') + (fail ? 'window.__cg.fail = true;' : ''));
  page.sdkRequests = () => sdkRequests;
  if (slow) {
    const cdp = await page.context().newCDPSession(page);
    await cdp.send('Network.enable');
    // ~8 Mbit/s, 80 ms: a slow home connection.
    await cdp.send('Network.emulateNetworkConditions', { offline: false, latency: 80, downloadThroughput: 1000000, uploadThroughput: 250000 });
  }
  await page.goto(url);
  return page;
}

(async () => {
  if (!fs.existsSync(path.join(BUILD, 'index.html'))) { console.error(`no web build at ${BUILD} (run tools/crazygames_build.sh)`); process.exit(2); }
  if (OUT) fs.mkdirSync(OUT, { recursive: true });
  const srv = await serve(BUILD);
  const url = `http://127.0.0.1:${srv.address().port}/index.html`;
  const rich = profileJson('rich');
  console.log(`WEB ${BUILD} (${url})`);
  const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] });

  // 1-2. A first launch on a slow connection: loading screen, then Patient Zero.
  const errors = [];
  let page = await openGame(browser, url, null, true, errors);
  const t0 = Date.now();
  await page.waitForTimeout(1200);
  await shot(page, 'load_1s');
  let probs = [], notes = [];
  const loading = await page.evaluate(() => [...document.body.querySelectorAll('*')]
    .filter((e) => !['CANVAS', 'SCRIPT', 'STYLE'].includes(e.tagName) && e.offsetParent !== null && e.getBoundingClientRect().width > 50)
    .map((e) => e.id || String(e.className) || e.tagName));
  if (!loading.length) probs.push('S3 nothing but the canvas on screen 1.2 s into a slow load (no loading screen)');
  else notes.push('loading screen at 1.2 s: ' + loading.slice(0, 4).join(', '));
  if (!(await waitFor(page, "window.__cg.calls.some(c => c[0] === 'start')", 180))) probs.push('S1 the game never started on a slow connection (no gameplayStart in 180 s)');
  else notes.push(`playing ${((Date.now() - t0) / 1000).toFixed(1)} s after the page opened (throttled to ~8 Mbit/s)`);
  await shot(page, 'first_launch');
  result('slow load: loading screen, then play', probs, notes);

  probs = []; notes = [];
  const ctx = await page.evaluate('window.__ctx.map(c => c.state)');
  notes.push('audio before any tap: ' + (ctx.length ? ctx.join(',') : 'no context yet'));
  // (Headless Chromium's autoplay rules differ from a real browser's, so the
  // state before the tap is only noted; the tap must leave audio running.)
  await page.mouse.click(640, 360);
  await page.waitForTimeout(1500);
  const ctx2 = await page.evaluate('window.__ctx.map(c => c.state)');
  notes.push('after the first tap: ' + ctx2.join(','));
  if (!ctx2.includes('running')) probs.push('S2 no sound after the first tap (audio context ' + ctx2.join(',') + ')');
  result('audio unlocks on the first tap', probs, notes);
  await page.context().close();

  // 2b. The cloud save can't be read (the SDK throws) or isn't valid JSON: the
  // game must start, and must not write its fresh local save over it (B-034).
  for (const [how, text] of [['throws', ''], ['damaged', '{"gold": 987']]) {
    const errs = [];
    page = await openGame(browser, url, text || null, false, errs, how === 'throws');
    probs = []; notes = [];
    if (!(await waitFor(page, "window.__cg.calls.some(c => c[0] === 'start')", 90))) probs.push('S1 the game did not start');
    await page.waitForTimeout(3000);
    const saves = (await calls(page, 'save')).length;
    if (saves) probs.push(`S1 wrote over the unread cloud save ${saves} time(s)`);
    result(`cloud save ${how}: left alone`, probs, notes);
    await page.context().close();
  }

  // 3-4. A returning player (rich cloud save): start a run, lose focus, resize.
  const errors2 = [];
  page = await openGame(browser, url, rich, false, errors2);
  probs = []; notes = [];
  if (!(await waitFor(page, 'window.__wasmMem !== undefined', 60))) notes.push('wasm memory not found (memory check uses the JS heap only)');
  await page.waitForTimeout(6000);
  await page.mouse.click(640, 360); // focus + audio
  await page.waitForTimeout(500);
  await shot(page, 'menu');
  const n0 = (await calls(page, 'start')).length;
  for (let i = 0; i < 12 && (await calls(page, 'start')).length === n0; i++) {
    await page.keyboard.press('Enter'); // PLAY, then the first mode, until a run starts
    await page.waitForTimeout(700);
  }
  if ((await calls(page, 'start')).length === n0) {
    probs.push('S2 could not start a run from the keyboard (Enter) on the menu');
    await shot(page, 'no_run');
  } else {
    await page.keyboard.down('ArrowLeft'); await page.waitForTimeout(1500); await page.keyboard.up('ArrowLeft');
    const s0 = (await calls(page, 'stop')).length;
    // A real tab switch or a click outside the game's iframe: the page goes
    // hidden (tab) and the window and the focused canvas get 'blur'.
    const other = await page.context().newPage();
    await other.bringToFront();
    await page.evaluate(() => {
      Object.defineProperty(document, 'visibilityState', { value: 'hidden', configurable: true });
      Object.defineProperty(document, 'hidden', { value: true, configurable: true });
      document.dispatchEvent(new Event('visibilitychange'));
      window.dispatchEvent(new Event('blur'));
      const c = document.querySelector('canvas'); if (c) c.dispatchEvent(new FocusEvent('blur'));
    });
    await page.waitForTimeout(800);
    await other.close();
    await page.bringToFront();
    await shot(page, 'focus_lost');
    if ((await calls(page, 'stop')).length === s0) probs.push('S2 losing focus mid-run did not pause play (no gameplayStop)');
    else notes.push('focus lost → paused (gameplayStop)');
    await page.evaluate(() => {
      Object.defineProperty(document, 'visibilityState', { value: 'visible', configurable: true });
      Object.defineProperty(document, 'hidden', { value: false, configurable: true });
      document.dispatchEvent(new Event('visibilitychange'));
      window.dispatchEvent(new Event('focus'));
      const c = document.querySelector('canvas'); if (c) { c.focus(); c.dispatchEvent(new FocusEvent('focus')); }
    });
    await page.waitForTimeout(300);
    const n1 = (await calls(page, 'start')).length;
    await page.keyboard.press('Backspace');
    await page.waitForTimeout(800);
    if ((await calls(page, 'start')).length === n1) { probs.push('S2 Backspace on the pause screen did not resume play'); await shot(page, 'no_resume'); }
    else notes.push('Backspace → playing again (gameplayStart)');
  }
  result('focus loss pauses, Backspace resumes', probs, notes);

  probs = []; notes = [];
  for (const [w, h] of [[1920, 1080], [1280, 720], [800, 600]]) {
    await page.setViewportSize({ width: w, height: h });
    await page.waitForTimeout(800);
    const cs = await page.evaluate(() => { const r = document.querySelector('canvas').getBoundingClientRect(); return [r.width, r.height]; });
    if (Math.abs(cs[0] - w) > 2 || Math.abs(cs[1] - h) > 2) probs.push(`S2 at ${w}x${h} the canvas is ${cs[0]}x${cs[1]}`);
    await shot(page, `size_${w}x${h}`);
  }
  notes.push('canvas checked at 1920x1080 (fullscreen size), 1280x720, 800x600');
  await page.setViewportSize({ width: 1280, height: 720 });
  result('resize like entering/leaving fullscreen', probs, notes);

  // 5. Memory over a long session: a keyboard monkey for --minutes.
  probs = []; notes = [];
  let seed = 5;
  const rnd = () => { seed = (seed * 1103515245 + 12345) & 0x7fffffff; return seed / 0x7fffffff; };
  const samples = [];
  const memJs = '[window.__wasmMem ? window.__wasmMem.buffer.byteLength : 0, performance.memory ? performance.memory.usedJSHeapSize : 0]';
  const start = Date.now(), end = start + MINUTES * 60000;
  let nextSample = 0, held = null;
  const keys = ['ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown'];
  const startsBefore = (await calls(page, 'start')).length;
  while (Date.now() < end) {
    if (Date.now() >= nextSample) { samples.push([Math.round((Date.now() - start) / 1000), ...(await page.evaluate(memJs))]); nextSample = Date.now() + 30000; }
    const r = rnd();
    if (held) { await page.keyboard.up(held); held = null; }
    if (r < 0.55) { held = keys[Math.floor(rnd() * 4)]; await page.keyboard.down(held); }
    else if (r < 0.75) await page.keyboard.press('Enter');
    else if (r < 0.85) await page.keyboard.press('Space');
    else if (r < 0.9) await page.keyboard.press('e');
    else if (r < 0.93) await page.keyboard.press('Backspace');
    else await page.keyboard.press('q');
    await page.waitForTimeout(150 + Math.floor(rnd() * 750));
  }
  if (held) await page.keyboard.up(held);
  samples.push([Math.round(MINUTES * 60), ...(await page.evaluate(memJs))]);
  const mb = (b) => b / 1048576;
  notes.push(`${(await calls(page, 'start')).length - startsBefore} gameplayStart(s), ${(await calls(page, 'save')).length} cloud save(s) in ${MINUTES} min`);
  notes.push('wasm heap MB: ' + samples.map((s) => mb(s[1]).toFixed(0)).join(' '));
  notes.push('JS heap MB:   ' + samples.map((s) => mb(s[2]).toFixed(1)).join(' '));
  const half = Math.floor(samples.length / 2);
  if (half >= 2) {
    const jsFirst = Math.max(...samples.slice(0, half).map((s) => s[2]));
    const jsLast = Math.max(...samples.slice(half).map((s) => s[2]));
    if (jsLast > jsFirst * 1.5 && jsLast - jsFirst > 20 * 1048576) probs.push(`S2 the JS heap keeps growing (${mb(jsFirst).toFixed(1)} → ${mb(jsLast).toFixed(1)} MB)`);
    const wMid = samples[half][1], wEnd = samples[samples.length - 1][1];
    if (wEnd > wMid * 1.25 && wEnd - wMid > 32 * 1048576) probs.push(`S2 the wasm heap keeps growing in the second half (${mb(wMid).toFixed(0)} → ${mb(wEnd).toFixed(0)} MB)`);
  }
  await shot(page, 'after_session');
  for (const e of errors.concat(errors2)) probs.push('S1 ' + e);
  result(`memory over a ${MINUTES}-minute session`, probs, notes);
  await browser.close();
  srv.close();
  console.log(`WEB ${fails ? 'FAIL' : 'ok'}: ${fails} check(s) failed`);
  process.exit(fails ? 1 : 0);
})();
