#!/usr/bin/env node
/*
 * Takes the store screenshots from the web build (same code as the phones).
 *
 *   flutter build web --release --no-web-resources-cdn
 *   node tool/store_shots.js            # every set (about 2 minutes)
 *   node tool/store_shots.js phone      # one set
 *   node tool/store_shots.js check out/ # results, revive and pause screens,
 *                                       # in a light and a dark theme
 *
 * Needs Playwright with Chromium. Order matters: stores show the first
 * images most, so gameplay comes first.
 */
'use strict';
const { chromium } = require('playwright');
const http = require('http');
const fs = require('fs');
const path = require('path');

const repo = path.join(__dirname, '..');
const web = path.join(repo, 'build/web');
const SETS = {
  phone: { dir: 'store/screenshots', prefix: 'phone', w: 360, h: 640, dpr: 3 },
  iphone: { dir: 'store/screenshots_ios', prefix: 'iphone69', w: 440, h: 956, dpr: 3 },
  ipad: { dir: 'store/screenshots_ios', prefix: 'ipad13', w: 1032, h: 1376, dpr: 2 },
  tablet: { dir: 'store/screenshots_tablet', prefix: 'tablet', w: 720, h: 1280, dpr: 2 },
  tabletland: { dir: 'store/screenshots_tablet', prefix: 'tabletland', w: 1280, h: 720, dpr: 2 },
};

// '.' is empty, 0-6 a block colour.
const cells = (rows) => rows.join('').split('').map((c) => (c === '.' ? null : +c));
const piece = (rows, k) => ({
  c: rows.flatMap((r, i) => r.split('').flatMap((x, j) => (x === '#' ? [[i, j]] : []))),
  k,
});
const save = (rows, tray, extra) => JSON.stringify({
  v: 1, size: 8, board: cells(rows), tray, score: 1840, combo: 3, maxCombo: 4, lines: 21, moves: 44,
  perfect: 0, revives: 0, sinceClear: 0, elapsedMs: 240000, ...extra,
});
const PLAY = save(
  ['........', '.....2..', '....22..', '1...2.55', '11.33.5.', '01.3346.', '0044.466', '00.41166'],
  [piece(['##', '##'], 0), piece(['#..', '###'], 3), piece(['###'], 5)],
);
const OCEAN = save(
  ['........', '..4.....', '.44...1.', '.4..5511', '22.6651.', '2.36.00.', '233.4400', '.35544.1'],
  [piece(['#', '#', '#'], 6), piece(['##', '#.'], 3), piece(['.#.', '###'], 2)],
  { score: 2460 },
);
// Nothing in the tray fits. `revives: 1` skips the revive pop-up.
const FULL = ['0.1.2.3.', '.4.5.6.0', '1.2.3.4.', '.5.6.0.1', '2.3.4.5.', '.6.0.1.2', '3.4.5.6.', '.0.1.2.3'];
const BIG = [piece(['##', '##'], 0), piece(['###'], 3), piece(['##', '##'], 5)];

const base = {
  tutorialDone: true, bestScore: 3120, coins: 640, xp: 2600, gamesPlayed: 0, journeyLevel: 6,
  journeyStars: JSON.stringify({ 1: 3, 2: 3, 3: 2, 4: 3, 5: 3 }), ownedThemes: 'dawn,night,ocean',
  musicOn: false, soundOn: false,
};
const button = (re) => async (p) => {
  await p.getByRole('button', { name: re }).first().click();
  await p.waitForTimeout(1600);
};
const STORE = [
  { name: '1_game', data: { savedGame: PLAY }, go: button(/Continue Classic/) },
  { name: '2_ocean', data: { savedGame: OCEAN, theme: 'ocean' }, go: button(/Continue Classic/) },
  { name: '3_journey', data: {}, go: button(/Journey/) },
  { name: '4_home', data: {}, go: async () => {} },
  { name: '5_themes', data: {}, go: button(/Themes/) },
];
const later = (ms) => async (p) => {
  await button(/Continue Classic/)(p);
  await p.waitForTimeout(ms);
};
const CHECK = ['dawn', 'night'].flatMap((theme) => [
  { name: `${theme}_lost`, data: { theme, savedGame: save(FULL, BIG, { revives: 1 }) }, go: later(0) },
  { name: `${theme}_result`, data: { theme, savedGame: save(FULL, BIG, { revives: 1 }) }, go: later(2500) },
  { name: `${theme}_revive`, data: { theme, savedGame: save(FULL, BIG) }, go: later(3500) },
  { name: `${theme}_daily`, data: { theme }, go: button(/Daily/) },
  { name: `${theme}_spin`, data: { theme }, go: button(/Spin/) },
  { name: `${theme}_goals`, data: { theme }, go: button(/Goals/) },
  { name: `${theme}_pause`, data: { theme, savedGame: PLAY }, go: async (p) => { await button(/Continue Classic/)(p); await button(/Pause/)(p); } },
  { name: `${theme}_settings`, data: { theme }, go: button(/Settings/) },
]);

const MIME = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.json': 'application/json' };
function serve() {
  return http.createServer((q, r) => {
    let f = path.join(web, path.normalize(decodeURIComponent(q.url.split('?')[0])));
    if (f.endsWith('/')) f += 'index.html';
    fs.readFile(f, (e, b) => {
      r.writeHead(e ? 404 : 200, { 'content-type': MIME[path.extname(f)] || 'application/octet-stream' });
      r.end(e ? '' : b);
    });
  }).listen(0, '127.0.0.1');
}

(async () => {
  const [which, checkDir] = process.argv.slice(2);
  const srv = serve();
  await new Promise((ok) => srv.once('listening', ok));
  const url = `http://127.0.0.1:${srv.address().port}/`;
  const browser = await chromium.launch();
  const jobs = which === 'check'
    ? CHECK.map((s) => ({ ...s, set: { w: 390, h: 760, dpr: 1 }, file: path.join(checkDir || 'build/shots', `${s.name}.png`) }))
    : Object.entries(SETS).filter(([k]) => !which || k === which)
        .flatMap(([, set]) => STORE.map((s) => ({ ...s, set, file: path.join(repo, set.dir, `${set.prefix}_${s.name}.png`) })));
  let failed = 0;
  const work = async () => {
    for (let j = jobs.shift(); j; j = jobs.shift()) {
      const ctx = await browser.newContext({ viewport: { width: j.set.w, height: j.set.h }, deviceScaleFactor: j.set.dpr, locale: 'en-US' });
      try {
        await ctx.addInitScript((d) => {
          for (const [k, v] of Object.entries(d)) localStorage.setItem('flutter.' + k, JSON.stringify(v));
        }, { ...base, ...j.data });
        const p = await ctx.newPage();
        p.on('pageerror', (e) => console.error(j.name, 'page error:', e.message));
        await p.goto(url);
        const a11y = p.locator('flt-semantics-placeholder');
        await a11y.waitFor({ state: 'attached', timeout: 45000 });
        await a11y.evaluate((e) => e.click());
        await p.waitForTimeout(1500);
        await j.go(p);
        fs.mkdirSync(path.dirname(j.file), { recursive: true });
        await p.screenshot({ path: j.file });
        console.log(path.relative(process.cwd(), j.file));
      } catch (e) {
        failed++;
        console.error('FAILED', j.name, String(e.message).split('\n')[0]);
      }
      await ctx.close();
    }
  };
  await Promise.all([work(), work(), work(), work()]);
  await browser.close();
  srv.close();
  process.exit(failed ? 1 : 0);
})();
