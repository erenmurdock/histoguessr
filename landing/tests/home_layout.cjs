// Opens the home page in a headless Chrome at several window sizes and prints
// what it measured as JSON. Used by test_home_layout.py.
// node home_layout.cjs <chrome> <profile dir> <page url> <"WxH,WxH,...">
const { spawn } = require('node:child_process');
const { existsSync, readFileSync, rmSync } = require('node:fs');
const { join } = require('node:path');

const [chrome, profile, page, sizes] = process.argv.slice(2);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const portFile = join(profile, 'DevToolsActivePort');
rmSync(portFile, { force: true });
const browser = spawn(
  chrome,
  ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--no-first-run',
    '--remote-debugging-port=0', `--user-data-dir=${profile}`, 'about:blank'],
  { stdio: 'ignore' },
);
async function main() {
  let target;
  for (let i = 0; i < 100 && !target; i++) {
    await sleep(150);
    if (!existsSync(portFile)) continue;
    try {
      const port = readFileSync(portFile, 'utf8').split('\n')[0].trim();
      const list = await (await fetch(`http://127.0.0.1:${port}/json`)).json();
      target = list.find((t) => t.type === 'page');
    } catch { /* not ready yet */ }
  }
  if (!target) throw new Error('Chrome did not start');
  const ws = new WebSocket(target.webSocketDebuggerUrl);
  await new Promise((r) => { ws.onopen = r; });
  const waiting = new Map();
  let id = 0;
  ws.onmessage = (m) => {
    const d = JSON.parse(m.data);
    if (d.id) waiting.get(d.id)(d.result ?? d.error);
  };
  const call = (method, params = {}) =>
    new Promise((r) => { waiting.set(++id, r); ws.send(JSON.stringify({ id, method, params })); });
  const evaluate = async (f) => {
    const r = await call('Runtime.evaluate', {
      expression: `(${f})()`, awaitPromise: true, returnByValue: true,
    });
    if (!r.result || r.exceptionDetails) throw new Error(JSON.stringify(r));
    return r.result.value;
  };
  const resize = (width, height) => call('Emulation.setDeviceMetricsOverride', {
    width, height, deviceScaleFactor: 1, mobile: width < 700,
  });
  const motion = (value) => call('Emulation.setEmulatedMedia', {
    features: [{ name: 'prefers-reduced-motion', value }],
  });

  // Runs in the page.
  const measure = async () => {
    const twoFrames = () => new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)));
    await twoFrames();
    const box = (s) => document.querySelector(s).getBoundingClientRect();
    const run = document.querySelector('.fh-strip').getAnimations()[0];
    const at = (t) => {
      run.pause();
      run.currentTime = t;
      return [...document.querySelectorAll('.fh-cell')]
        .map((c) => ({ x: c.getBoundingClientRect().left, w: c.offsetWidth, src: c.firstElementChild.dataset.photo }))
        .filter((c) => c.x + c.w > 1 && c.x < innerWidth - 1)
        .map((c) => [Math.round(c.x * 10) / 10, c.src]);
    };
    const start = at(0);
    const end = at(113999.999);
    const film = box('.fh-film'), strip = box('.fh-strip'), photo = box('.fh-photo');
    const h1 = box('.fh-hero h1'), start_ = box('.fh-start');
    // Photos in view at either end that are not loading yet.
    const missing = [...document.querySelectorAll('.fh-photo')].filter((p) => {
      const b = p.getBoundingClientRect();
      return b.right > 0 && b.left < innerWidth && !p.querySelector('img');
    }).length;
    run.currentTime = 0;
    run.play();
    return {
      missing,
      width: innerWidth, height: innerHeight,
      overflow: document.documentElement.scrollWidth - innerWidth,
      header: box('.fh-header').height,
      filmBottom: film.bottom, nextTop: box('.fh-steps').top,
      photo: [photo.width, photo.height],
      stripRight: strip.right,
      yearsBottom: box('.fh-years').bottom, buttonBottom: box('.fh-btn').bottom,
      yearsRight: box('.fh-years').right, menuRight: box('.fh-login').right,
      titleAboveButton: h1.bottom <= start_.top,
      start, end,
    };
  };

  await call('Page.enable');
  await motion('no-preference');
  const list = sizes.split(',').map((s) => s.split('x').map(Number));
  const out = { sizes: {} };
  const seenPhotos = () => [...document.querySelectorAll('.fh-photo')]
    .filter((p) => p.querySelector('img')).map((p) => p.dataset.photo);
  const ready = async () => {
    for (let i = 0; i < 50 && !(await evaluate(() => document.readyState === 'complete' && !!document.querySelector('.fh-film'))); i++) await sleep(100);
  };
  // What a phone and a desktop load at once, and two ticks later.
  out.load = {};
  for (const [w, h] of [[390, 844], [1536, 730]]) {
    await resize(w, h);
    await call('Page.navigate', { url: 'about:blank' });
    await call('Page.navigate', { url: page });
    await sleep(300);
    await ready();
    const first = await evaluate(seenPhotos);
    await sleep(4600);
    out.load[w] = { first, later: await evaluate(seenPhotos) };
  }
  await resize(...list[0]);
  await call('Page.navigate', { url: page });
  await sleep(300);
  await ready();
  await evaluate(async () => { await document.fonts.ready; });
  // One page, resized: every size after the first also checks a live resize.
  for (const [w, h] of list) {
    await resize(w, h);
    out.sizes[`${w}x${h}`] = await evaluate(measure);
  }
  await motion('reduce');
  out.reducedAnimations = await evaluate(() => document.querySelector('.fh-strip').getAnimations().length);
  console.log(JSON.stringify(out));
  await call('Browser.close');
}

main()
  .catch((e) => {
    console.error(e);
    process.exitCode = 1;
  })
  .finally(() => {
    browser.kill();
    process.exit();
  });
